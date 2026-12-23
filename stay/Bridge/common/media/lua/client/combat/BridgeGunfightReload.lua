BridgeGunfight = BridgeGunfight or {}
local GF = BridgeGunfight
local U = GF.U
local M = GF.M
local C = GF.C
local GUN = C.GUN
local RELOAD = C.RELOAD
local PEEK = C.PEEK
local MELEE = C.MELEE
local FIRE = C.FIRE
local K = C.K

function BridgeGunfight.clearManualEjectHold()
    BridgeGunfight.manualEjectHold = false
    BridgeGunfight.manualEjectGunId = nil
    BridgeGunfight.manualEjectMagId = nil
    BridgeGunfight.manualEjectAt = nil
end

function BridgeGunfight.manualEjectHoldActive(item)
    if not BridgeGunfight.manualEjectHold then return false end
    local now = Bridge.time or 0
    if BridgeFight ~= nil and BridgeFight.target ~= nil then
        BridgeGunfight.clearManualEjectHold()
        return false
    end
    if BridgeGunfight.assignedId == nil or BridgeGunfight.assignedId ~= BridgeGunfight.manualEjectGunId then
        BridgeGunfight.clearManualEjectHold()
        return false
    end
    if now - (BridgeGunfight.manualEjectAt or now) >= K.MANUAL_EJECT_HOLD then
        BridgeGunfight.clearManualEjectHold()
        return false
    end
    return item ~= nil and item:getID() == BridgeGunfight.assignedId
end


local function magCareTicks(gun)
    local base = RELOAD.LOAD_HANDGUN
    if gun ~= nil and gun.reloadFamily == "rifle" then base = RELOAD.LOAD_RIFLE end
    return U.stageTicks(base)
end


local function handAlive(item)
    local ok = false
    if item ~= nil then pcall(function() ok = item:getContainer() ~= nil end) end
    return ok
end


function GF._.magCareBegin(body, magazine, skipAnim)
    BridgeGunfight.magCareHand1 = nil
    BridgeGunfight.magCareHand2 = nil
    pcall(function() BridgeGunfight.magCareHand1 = body:getPrimaryHandItem() end)
    pcall(function() BridgeGunfight.magCareHand2 = body:getSecondaryHandItem() end)
    pcall(function() body:setPrimaryHandItem(nil) end)
    pcall(function() body:setSecondaryHandItem(nil) end)
    if magazine ~= nil then
        pcall(function() body:setSecondaryHandItem(magazine) end)
    end
    pcall(function() body:setVariable(RELOAD.VAR, U.reloadFactor()) end)
    pcall(function() body:resetEquippedHandsModels() end)
    if not skipAnim and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        GF._.maintenancePlant(body, "NA_InsertBullets")
    end
end


function GF._.magCareEnd(body)
    local h1, h2 = BridgeGunfight.magCareHand1, BridgeGunfight.magCareHand2
    BridgeGunfight.magCareHand1 = nil
    BridgeGunfight.magCareHand2 = nil
    if body == nil then return end
    pcall(function() body:setPrimaryHandItem(nil) end)
    pcall(function() body:setSecondaryHandItem(nil) end)
    if handAlive(h1) then pcall(function() body:setPrimaryHandItem(h1) end) end
    if handAlive(h2) and h2 ~= h1 then pcall(function() body:setSecondaryHandItem(h2) end) end
    pcall(function() body:setVariable(RELOAD.VAR, 1) end)
    pcall(function() body:resetEquippedHandsModels() end)
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        U.clearBump(body)
    end
end


local function finishMagCare(body, reason)
    if BridgeGunfight.magCareStage == nil then return end
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    local mode = BridgeGunfight.magCareMode
    local mag = BridgeGunfight.magCareMag
    local desc = BridgeGunfight.magCareDesc
    local magName = Bridge.itemLabel(mag)
    if magName == nil and type(desc) == "table" and type(desc.fullType) == "string" then
        magName = string.match(desc.fullType, "%.([^%.]+)$") or desc.fullType
        magName = string.gsub(magName, "_", " ")
    end
    if magName == nil then magName = "magazine" end
    if reason == "magazine full" or reason == "magazine empty" then
        Bridge.noteEvent("mag_care", tostring(mode or "care") .. " " .. tostring(magName))
    end
    BridgeGunfight.magCareStage = nil
    BridgeGunfight.magCareUntil = nil
    BridgeGunfight.magCareStageAt = nil
    BridgeGunfight.magCareStageTicks = 0
    BridgeGunfight.magCareMagId = nil
    BridgeGunfight.magCareMag = nil
    BridgeGunfight.magCareItems = nil
    BridgeGunfight.magCareMode = nil
    BridgeGunfight.magCareDesc = nil
    BridgeGunfight.magCareBody = nil
    BridgeGunfight.magCareBoxAt = nil
    BridgeGunfight.magCareBoxTicks = 0
    BridgeGunfight.careUiAt = nil
    BridgeGunfight.magCareAt = Bridge.time or 0
    BridgeGunfight.info = "magazine ready"
    GF._.magCareEnd(body)
    if BridgeWeapon ~= nil then pcall(function() BridgeWeapon.lost = nil end) end
    U.log("magazine care done: " .. tostring(reason))
end


function GF._.advanceMagCare(body, gun)
    local now = Bridge.time or 0
    local uiDue = U.careUiDue()
    if uiDue then U.showGunBar(GF._.magCareProgress()) end
    if not U.actionElapsed(BridgeGunfight.magCareStageAt, BridgeGunfight.magCareStageTicks) then
        if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
            GF._.maintenancePlant(body, "NA_InsertBullets")
        end
        return true
    end
    local magazine = nil
    if body ~= nil and BridgeGunfight.magCareMagId ~= nil then
        pcall(function() magazine = BridgeGunRules.findItemById(body, BridgeGunfight.magCareMagId) end)
    end
    if magazine == nil then magazine = BridgeGunfight.magCareMag end
    local alive = false
    if magazine ~= nil then
        pcall(function() alive = magazine:getContainer() ~= nil end)
    end
    if not alive then
        finishMagCare(body, "magazine gone")
        return false
    end
    if BridgeGunfight.magCareMode == "unload" then
        local left = 0
        if Bridge ~= nil and Bridge.mp then
            pcall(function()
                sendClientCommand(BridgeData.owner(), "Bridge", "gunUnloadMagOne",
                    { magId = magazine:getID() })
            end)
            left = math.max(0, (tonumber(BridgeGunfight.magCareRounds) or BridgeGunRules.roundsOf(magazine)) - 1)
        else
            local roundItem, nleft = BridgeGunRules.popMagazineRound(body, magazine)
            if roundItem == nil then
                finishMagCare(body, "magazine empty")
                return false
            end
            BridgeGunRules.placeItem(body, roundItem)
            if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
            left = tonumber(nleft) or 0
        end
        GF._.clearAmmoPresence()
        BridgeGunfight.magCareRounds = left
        BridgeGunfight.info = "unloading magazine " .. tostring(left)
        U.playGunSound(body, "MagazineInsertAmmo")
        U.logf("magazine care unloaded left=%d", left)
        if left <= 0 then
            finishMagCare(body, "magazine empty")
            return false
        end
        local nextTicks = U.stageTicks(RELOAD.ROUND_MAGAZINE)
        BridgeGunfight.magCareStageAt = now
        BridgeGunfight.magCareStageTicks = nextTicks
        BridgeGunfight.magCareUntil = now + (nextTicks / U.speedMult())
        if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
            GF._.maintenancePlant(body, "NA_InsertBullets")
        end
        return true
    end
    local items = BridgeGunfight.magCareItems
    if items == nil then items = BridgeInventoryScan.items(body) end
    local removed = BridgeGunRules.removeOneLooseRound(body, gun, items)
    if removed == nil then
        local box = BridgeGunRules.findAmmoBox(body, gun, items)
        if box == nil then
            finishMagCare(body, "no loose rounds")
            return false
        end
        if BridgeGunfight.magCareBoxAt == nil then
            BridgeGunfight.magCareBoxAt = now
            BridgeGunfight.magCareBoxTicks = math.max(15, tonumber(box.ticks) or 75)
            BridgeGunfight.info = "opening " .. tostring(box.type)
            U.logf("magazine care: opening box %s -> %s", tostring(box.type), tostring(box.out))
            if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
                GF._.maintenancePlant(body, "NA_OpenAmmoBox")
            end
            return true
        end
        if not U.actionElapsed(BridgeGunfight.magCareBoxAt, BridgeGunfight.magCareBoxTicks) then
            if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
                GF._.maintenancePlant(body, "NA_OpenAmmoBox")
            end
            return true
        end
        BridgeGunfight.magCareBoxAt = nil
        BridgeGunfight.magCareBoxTicks = 0
        local opened = false
        pcall(function() opened = BridgeGunRules.openAmmoBox(body, box.item, box.out, box.amount) == true end)
        if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
        GF._.clearAmmoPresence()
        BridgeGunfight.magCareItems = BridgeInventoryScan.items(body)
        if not opened then
            finishMagCare(body, "ammo box failed")
            return false
        end
        U.logf("magazine care: opened box %s +%d %s", tostring(box.type), box.amount or 0, tostring(box.out))
        return true
    end
    GF._.clearAmmoPresence()
    items = BridgeInventoryScan.items(body)
    BridgeGunfight.magCareItems = items
    local got = 1
    U.tellLoadOne(removed, BridgeGunfight.magCareMagId)
    local maxAmmo = tonumber(gun and gun.maxAmmo) or 0
    local magMax = 0
    pcall(function() magMax = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
    if magMax > 0 then maxAmmo = magMax end
    local rounds = BridgeGunRules.roundsOf(magazine) + got
    if maxAmmo > 0 and rounds > maxAmmo then rounds = maxAmmo end
    BridgeGunRules.setRounds(magazine, rounds, false)
    local removedType = nil
    pcall(function() removedType = removed:getFullType() end)
    if type(removedType) == "string" then
        BridgeGunRules.ggsInsertLoadedRound(magazine, removedType)
    end
    pcall(function()
        local removedAmmo = removed:getAmmoType()
        if removedAmmo ~= nil then magazine:setAmmoType(removedAmmo) end
    end)
    U.playGunSound(body, "MagazineInsertAmmo")
    if BridgeSkills ~= nil and BridgeSkills.add ~= nil then
        pcall(function() BridgeSkills.add("Reloading", got, "round") end)
    end
    BridgeGunfight.magCareRounds = rounds
    BridgeGunfight.info = "loading magazine " .. tostring(rounds) .. "/" .. tostring(maxAmmo)
    U.logf("magazine care loaded %s/%s", tostring(rounds), tostring(maxAmmo))
    if maxAmmo > 0 and rounds >= maxAmmo then
        finishMagCare(body, "magazine full")
        return false
    end
    local _, total = BridgeGunRules.findLooseRounds(body, gun, 1, items)
    if total <= 0 and BridgeGunRules.findAmmoBox(body, gun, items) == nil then
        finishMagCare(body, "no loose rounds")
        return false
    end
    local nextTicks = U.stageTicks(RELOAD.ROUND_MAGAZINE)
    BridgeGunfight.magCareStageAt = now
    BridgeGunfight.magCareStageTicks = nextTicks
    BridgeGunfight.magCareUntil = now + (nextTicks / U.speedMult())
    if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        GF._.maintenancePlant(body, "NA_InsertBullets")
    end
    return true
end


function GF._.magazineCare(body, gun, force, items)
    if body == nil or gun == nil or not GF._.hasMagProfile(gun) then return false end
    if BridgeMove ~= nil and type(BridgeMove.followDebug) == "function" then
        BridgeMove.followDebug("care-enter", body, "enter", false, false)
    end
    if BridgeGunfight.magCareStage ~= nil then
        if BridgeFight ~= nil and BridgeFight.target ~= nil then
            finishMagCare(body, "target")
            BridgeGunfight.info = "magazine load cancelled"
            return false
        end
        return GF._.advanceMagCare(body, gun)
    end
    if GF._.transferHoldsReload(body) then return false end
    if force ~= true and not BridgeData.optionOf(Bridge.store, "gunMagCare") then return false end
    if BridgeFight == nil or BridgeFight.target ~= nil or BridgeFight.state == "swing" then return false end
    if BridgeGunfight.reloadStage ~= nil or BridgeGunfight.state ~= "idle" then return false end
    if BridgeTask ~= nil and BridgeTask.active then return false end
    if Bridge.time - (BridgeGunfight.magCareAt or 0) < magCareTicks(gun) then return false end
    local maxAmmo = tonumber(gun.maxAmmo) or 0
    if maxAmmo <= 0 then return false end
    items = items or BridgeInventoryScan.items(body)
    local _, total = BridgeGunRules.findLooseRounds(body, gun, 1, items)
    if total <= 0 then return false end
    local magazine = BridgeGunRules.findPartialMagazine(body, gun, items)
    if magazine == nil and BridgeGunfight.gunItem ~= nil then
        local inserted = false
        local clipType = nil
        pcall(function() inserted = BridgeGunfight.gunItem:isContainsClip() == true end)
        pcall(function()
            local part = BridgeGunfight.gunItem:getWeaponPart("Clip")
            if part ~= nil then clipType = part:getFullType() end
        end)
        local loaded = BridgeGunRules.findLoadedMagazine(body, gun, items)
        if loaded == nil and inserted and BridgeGunRules.roundsOf(BridgeGunfight.gunItem) <= 0 then
            magazine = BridgeGunRules.ejectMagazine(body, gun, 0)
            if magazine ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, 0, false)
                BridgeGunRules.ggsSyncCount(BridgeGunfight.gunItem)
                BridgeGunfight.rounds = 0
                GF._.clearAmmoPresence()
                U.logf("magazine care: ejected inserted magazine id=%s type=%s rounds=%d clipPart=%s",
                    tostring(magazine:getID()), tostring(gun.magazineType), BridgeGunRules.roundsOf(magazine),
                    tostring(clipType or "-"))
            else
                U.logf("magazine care: eject failed type=%s clipPart=%s",
                    tostring(gun.magazineType), tostring(clipType or "-"))
            end
        elseif not inserted and loaded == nil then
            local key = tostring(clipType)
            if BridgeGunfight.magCareLogged ~= key then
                BridgeGunfight.magCareLogged = key
                U.logf("magazine care: no magazine (containsClip=false clipPart=%s spareMags=0)",
                    tostring(clipType or "-"))
            end
        end
    end
    if magazine == nil then
        BridgeGunfight.magCareAt = Bridge.time or 0
        return false
    end
    local firstTicks = U.stageTicks(RELOAD.ROUND_MAGAZINE)
    BridgeGunfight.magCareStage = "load"
    BridgeGunfight.careUiAt = nil
    BridgeGunfight.magCareStageAt = Bridge.time or 0
    BridgeGunfight.magCareStageTicks = firstTicks
    BridgeGunfight.magCareMode = nil
    BridgeGunfight.magCareDesc = nil
    BridgeGunfight.magCareBody = nil
    BridgeGunfight.magCareMagId = magazine:getID()
    BridgeGunfight.magCareMag = magazine
    BridgeGunfight.magCareItems = items
    BridgeGunfight.magCareRounds = BridgeGunRules.roundsOf(magazine)
    BridgeGunfight.magCareBoxAt = nil
    BridgeGunfight.magCareBoxTicks = 0
    BridgeGunfight.magCareUntil = (Bridge.time or 0) + (firstTicks / U.speedMult())
    local startType, startCap = nil, 0
    pcall(function() startType = magazine:getFullType() end)
    pcall(function() startCap = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
    BridgeGunfight.info = "loading magazine"
    BridgeGunfight.magCareLogged = nil
    GF._.magCareBegin(body, magazine, BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving)
    U.logf("magazine care start type=%s rounds=%d cap=%d",
        tostring(startType or "-"), BridgeGunfight.magCareRounds or 0, startCap)
    return true
end


function BridgeGunfight.cancelMagCare(body)
    if BridgeGunfight.magCareStage == nil then return false end
    finishMagCare(body or BridgeGunfight.body, "cancelled")
    return true
end


function BridgeGunfight.magazineCareNow(body, magazine, mode)
    if body == nil or magazine == nil then return false end
    if BridgeGunfight.magCareStage ~= nil or BridgeGunfight.reloadStage ~= nil then return false end
    local alive = false
    pcall(function() alive = magazine:getContainer() ~= nil end)
    if not alive then return false end
    local desc = BridgeGunRules.magazineDesc(magazine)
    if type(desc) ~= "table" then return false end
    local items = BridgeInventoryScan.items(body)
    local rounds = BridgeGunRules.roundsOf(magazine)
    local maxAmmo = math.floor(tonumber(desc.maxAmmo) or 0)
    if mode == "unload" then
        if rounds <= 0 then return false end
    else
        mode = "load"
        if maxAmmo > 0 and rounds >= maxAmmo then return false end
        local _, total = BridgeGunRules.findLooseRounds(body, desc, 1, items)
        if (tonumber(total) or 0) <= 0 and BridgeGunRules.findAmmoBox(body, desc, items) == nil then return false end
    end
    local firstTicks = U.stageTicks(RELOAD.ROUND_MAGAZINE)
    BridgeGunfight.magCareMode = mode
    BridgeGunfight.magCareDesc = desc
    BridgeGunfight.magCareBody = body
    BridgeGunfight.magCareStage = "load"
    BridgeGunfight.careUiAt = nil
    BridgeGunfight.magCareStageAt = Bridge.time or 0
    BridgeGunfight.magCareStageTicks = firstTicks
    BridgeGunfight.magCareMagId = magazine:getID()
    BridgeGunfight.magCareMag = magazine
    BridgeGunfight.magCareItems = items
    BridgeGunfight.magCareRounds = rounds
    BridgeGunfight.magCareBoxAt = nil
    BridgeGunfight.magCareBoxTicks = 0
    BridgeGunfight.magCareUntil = (Bridge.time or 0) + (firstTicks / U.speedMult())
    BridgeGunfight.info = (mode == "unload") and "unloading magazine" or "loading magazine"
    GF._.magCareBegin(body, magazine, BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving)
    U.logf("magazine manual %s type=%s rounds=%d cap=%d", mode,
        tostring(desc.fullType or "-"), rounds, maxAmmo)
    return true
end


local function reloadingLevel()
    if BridgeSkills == nil or BridgeSkills.level == nil then return 0 end
    return BridgeSkills.level("Reloading") or 0
end

U.reloadFactor = function()
    return BridgeGunRules.reloadFactor(reloadingLevel())
end

U.stageTicks = function(base)
    local ticks = base / U.reloadFactor()
    if ticks < 6 then ticks = 6 end
    return math.floor(ticks + 0.5)
end

U.playGunSound = function(body, name)
    if body == nil or type(name) ~= "string" or name == "" then return end
    pcall(function()
        if BridgeSound ~= nil then BridgeSound.sfx(body, name) else body:getEmitter():playSound(name) end
    end)
end

local function applyReloadSpeed(body, factor)
    if body == nil then return end
    if factor == nil or factor <= 0 then factor = 1 end
    pcall(function() body:setVariable(RELOAD.VAR, 1 / factor) end)
end

function GF._.clearReloadSpeed(body)
    if body == nil then return end
    pcall(function() body:setVariable(RELOAD.VAR, 1) end)
end

U.bumpName = function(action, family, bow)
    if bow then
        if action == "unload" then return "NA_UnloadBow" end
        if action == "load" then return "NA_LoadBow" end
        return "NA_AimBow"
    end
    if family == "handgun" then
        if action == "unload" then return "NA_UnloadHandgun" end
        if action == "load" then return "NA_LoadHandgun" end
        return "NA_RackHandgun"
    end
    if family == "rifle" then
        if action == "unload" then return "NA_UnloadRifle" end
        if action == "load" then return "NA_LoadRifle" end
        return "NA_RackRifle"
    end
    if family == "shotgun" then
        if action == "unload" then return "NA_UnloadShotgun" end
        if action == "load" then return "NA_LoadShotgun" end
        return "NA_RackShotgun"
    end
    if family == "revolver" then
        if action == "unload" then return "NA_UnloadRevolver" end
        if action == "load" then return "NA_LoadRevolver" end
        return "NA_RackRevolver"
    end
    if action == "unload" then return "NA_UnloadRifleNoMag" end
    if action == "load" then return "NA_LoadRifleNoMag" end
    return "NA_RackRifleNoMag"
end

function GF._.tellReload(action, extra)
    if Bridge == nil or not Bridge.mp then return end
    local args = { action = action }
    if type(extra) == "table" then
        for k, v in pairs(extra) do args[k] = v end
    end
    pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "gunReload", args) end)
end


U.tellLoadOne = function(item, magId)
    if Bridge == nil or not Bridge.mp then return end
    local args = {}
    if item ~= nil then
        pcall(function()
            args.itemId = item:getID()
            args.itemType = item:getFullType()
        end)
    end
    if magId ~= nil then args.magId = magId end
    pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "gunLoadOne", args) end)
end

local function setReloadStage(body, stage, ticks, desc, family)
    local now = Bridge.time or 0
    local base = tonumber(ticks) or 0
    local mult = U.speedMult()
    BridgeGunfight.reloadStage = stage
    BridgeGunfight.reloadStageAt = now
    BridgeGunfight.reloadStageTicks = base
    BridgeGunfight.reloadUntil = now + (base / mult)
    U.vlog(string.format("reload stage %s base=%d x=%.2f at=%.1f", tostring(stage), base, mult, now))
    local name = U.bumpName(stage, family or BridgeGunfight.reloadFamily, GF._.isBowGun(desc or BridgeGunfight.gun))
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        GF._.plant(body, name)
    end
    pcall(function() body:setVariable(FIRE.VAR, false) end)
    local gun = desc or BridgeGunfight.gun or {}
    local sound = gun.insertSound
    if stage == "unload" then sound = gun.ejectSound
    elseif stage == "rack" then sound = gun.rackSound end
    U.playGunSound(body, sound)
end

local function finishReload(body)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    local external = BridgeGunfight.reloadMagId ~= nil
    local virtual = BridgeGunfight.reloadVirtual == true
    local clientAmmo = BridgeGunfight.reloadClientAmmo == true
    local taken = BridgeGunfight.reloadTaken or 0
    local sendRounds = BridgeGunfight.reloadNeed or BridgeGunfight.rounds or 0
    if virtual and (BridgeGunfight.rounds or 0) > 0 then sendRounds = BridgeGunfight.rounds end
    local baseLog = tonumber(BridgeGunfight.reloadBaseRounds) or 0
    local needLog = tonumber(BridgeGunfight.reloadNeed) or 0

    local maxAmmo = tonumber(BridgeGunfight.gun and BridgeGunfight.gun.maxAmmo) or 0
    if maxAmmo <= 0 then maxAmmo = tonumber(BridgeGunfight.maxAmmo) or 0 end
    local expected = tonumber(BridgeGunfight.reloadNeed) or 0
    if not external then
        expected = (tonumber(BridgeGunfight.reloadBaseRounds) or 0) + expected
        if maxAmmo > 0 and expected > maxAmmo then expected = maxAmmo end
    elseif maxAmmo > 0 and expected > maxAmmo then
        expected = maxAmmo
    end
    local authoritative = Bridge == nil or not Bridge.mp
    if authoritative and expected > (BridgeGunfight.rounds or 0) then
        BridgeGunfight.rounds = expected
    end
    local gunName = nil
    if BridgeGunfight.gun ~= nil then gunName = BridgeGunfight.gun.kind end
    if gunName == nil and BridgeGunfight.gunItem ~= nil then
        pcall(function() gunName = BridgeGunfight.gunItem:getName() end)
    end
    if gunName == nil then gunName = "gun" end
    Bridge.noteEvent("reload", tostring(gunName) .. " " .. tostring(BridgeGunfight.rounds or 0))

    if Bridge ~= nil and Bridge.mp then
        GF._.tellReload("complete", { rounds = sendRounds, external = external, taken = taken,
            maxAmmo = maxAmmo, magType = BridgeGunfight.gun and BridgeGunfight.gun.magazineType })
    end
    if authoritative and BridgeGunfight.gunItem ~= nil then
        BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds or 0, true)
    end
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadClientAmmo = false
    BridgeGunfight.reloadTaken = 0
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.reloadDoneAt = Bridge.time
    GF._.clearNeedCache()
    GF._.clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.lowCheckAt = nil
    GF._.clearReloadSpeed(body)
    BridgeGunfight.lowSaid = false
    BridgeGunfight.magLowSaid = false
    BridgeGunfight.aimUntil = (Bridge.time or 0) + BridgeGunRules.aimTicks(BridgeGunfight.gun, M.aimingLevel())
    BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
    BridgeGunfight.state = "aim"
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        GF._.plant(body, GF._.isBowGun(BridgeGunfight.gun) and "NA_AimBow"
            or ("NA_Aim" .. ((BridgeGunfight.gun and BridgeGunfight.gun.kind) or "Handgun")))
    end
    if Bridge ~= nil and Bridge.verbose and BridgeGunfight.target ~= nil then
        local mv, st, pa = false, false, false
        if BridgeMove ~= nil then
            mv = BridgeMove.moving == true
            st = BridgeMove.steering == true
            pa = BridgeMove.pathing == true
        end
        local d = 0
        pcall(function() d = U.dist(body, BridgeGunfight.target) end)
        U.vlog(string.format("aim resume t=%.0f d=%.1f mv=%s steer=%s path=%s ss=%s plant=%s",
            Bridge.time or 0, d, tostring(mv), tostring(st), tostring(pa),
            tostring(BridgeGunfight.stationarySince), tostring(BridgeGunfight.plantRequired)))
    end
    U.logf("reload done rounds=%d/%d base=%d need=%d taken=%d clientAmmo=%s",
        BridgeGunfight.rounds or 0, BridgeGunfight.maxAmmo or 0, baseLog, needLog,
        taken, tostring(clientAmmo))
    return false
end

function GF._.cancelReload(body, reason)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    if BridgeGunfight.reloadStage == nil then return false end
    if Bridge ~= nil and Bridge.mp then GF._.tellReload("cancel", {}) end
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.ejectOnly = false
    BridgeGunfight.ejectItemId = nil
    BridgeGunfight.ejectItem = nil
    BridgeGunfight.ejectDesc = nil
    BridgeGunfight.ejectFamily = nil
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.ejectPerRound = false
    BridgeGunfight.ejectRoundsLeft = 0
    BridgeGunfight.ejectRoundTicks = nil
    GF._.clearReloadSpeed(body)
    U.clearBump(body)
    BridgeGunfight.state = "idle"
    U.log("reload cancelled: " .. tostring(reason or "?"))
    return false
end

function BridgeGunfight.interruptReload(body, reason, quiet)
    local stopped = false
    local hadReload = BridgeGunfight.reloadStage ~= nil
    GF._.clearNeedCache()
    GF._.clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    if BridgeGunfight.magCareStage ~= nil then
        pcall(function() BridgeGunfight.cancelMagCare(body) end)
        stopped = true
    end
    if BridgeGunfight.reloadStage ~= nil then
        pcall(function() GF._.cancelReload(body, reason or "inventory transfer") end)
        stopped = true
    end
    if BridgeGunfight.ammoItem ~= nil then
        BridgeGunfight.ammoItem, BridgeGunfight.ammoOut, BridgeGunfight.ammoAmount = nil, nil, 0
        BridgeGunfight.ammoUntil = nil
        BridgeGunfight.ammoStageAt = nil
        BridgeGunfight.ammoStageTicks = 0
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 60
        pcall(function() GF._.magCareEnd(body) end)
        if BridgeWeapon ~= nil then pcall(function() BridgeWeapon.lost = nil end) end
        stopped = true
    end
    if stopped then
        BridgeGunfight.reloadHoldUntil = math.max(tonumber(BridgeGunfight.reloadHoldUntil) or 0,
            (Bridge.time or 0) + 120)
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        pcall(function() U.clearBump(body) end)
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "reload interrupted: " .. tostring(reason or "inventory transfer")
        if hadReload and quiet ~= true then
            pcall(function() BridgeCallout.reloadCancel() end)
        end
    end
    return stopped
end


function BridgeGunfight.ejectMagDesc(item, desc)
    local out = desc
    if type(out) ~= "table" then out = BridgeGunRules.describe(item) end
    local magType = nil
    pcall(function() magType = item:getMagazineType() end)
    if type(magType) ~= "string" or magType == "" then
        pcall(function()
            local part = item:getWeaponPart("Clip")
            if part ~= nil then magType = part:getFullType() end
        end)
    end
    if type(magType) == "string" and magType ~= "" then out.magazineType = magType end
    return out
end


local function clipEjectable(item, desc)
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    if not clip then return nil end
    local probe = BridgeGunfight.ejectMagDesc(item, desc)
    if type(probe) ~= "table" then return nil end
    local magType = probe.magazineType
    if type(magType) ~= "string" or magType == "" then return nil end
    return probe
end


function BridgeGunfight.canEjectGun(item)
    if item == nil or not BridgeGunRules.isGun(item) then return false end
    local desc = BridgeGunRules.describe(item)
    local internal = false
    if BridgeGunRules.gunsmith ~= nil then
        local ok = pcall(function() internal = BridgeGunRules.gunsmith.isInternal(item) == true end)
        if not ok then internal = false end
    end
    if desc.reloadFamily == "revolver" or internal then
        local probe = clipEjectable(item, desc)
        if probe == nil then return false end
        return true, probe
    end
    if not GF._.hasMagProfile(desc) then return false end
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    if not clip and BridgeGunRules.roundsOf(item) <= 0 then return false end
    return true, desc
end


function BridgeGunfight.canUnloadRounds(item)
    if item == nil or not BridgeGunRules.isGun(item) then return false end
    if BridgeGunRules.roundsOf(item) <= 0 then return false end
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    if clip then return false end
    local desc = BridgeGunRules.describe(item)
    if desc.reloadFamily == "revolver" then return true end
    if not GF._.hasMagProfile(desc) then return true end
    local internal = false
    if BridgeGunRules.gunsmith ~= nil then
        local ok = pcall(function() internal = BridgeGunRules.gunsmith.isInternal(item) == true end)
        if not ok then internal = false end
    end
    return internal == true
end


function BridgeGunfight.unloadRoundTicks(desc)
    local family = nil
    if type(desc) == "table" then family = desc.reloadFamily end
    if family == "revolver" then return RELOAD.ROUND_REVOLVER end
    if family == "shotgun" then return RELOAD.ROUND_SHOTGUN end
    return RELOAD.ROUND_RIFLE
end


function BridgeGunfight.ejectNow(body, item)
    if body == nil or item == nil then return false end
    local perRound = false
    local okRound = pcall(function() perRound = BridgeGunfight.canUnloadRounds(item) == true end)
    if not okRound then perRound = false end
    local magazine = false
    local desc = nil
    if not perRound then
        local canEject = false
        canEject, desc = BridgeGunfight.canEjectGun(item)
        magazine = canEject == true
    end
    if not perRound and not magazine then return false end
    if type(desc) ~= "table" then desc = BridgeGunRules.describe(item) end
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    local roundsNow = BridgeGunRules.roundsOf(item)
    if BridgeGunfight.ejectOnly then return false end

    BridgeGunfight.interruptReload(body, "manual eject", true)
    BridgeGunfight.body = body
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.fireUntil = nil
    pcall(function() body:setVariable(FIRE.VAR, false) end)
    BridgeGunfight.suspended = false
    BridgeGunfight.noAmmoUntil = nil
    if BridgeGunfight.manualEjectGunId ~= nil and BridgeGunfight.manualEjectGunId ~= item:getID() then
        BridgeGunfight.clearManualEjectHold()
    end

    BridgeGunfight.ejectOnly = true
    BridgeGunfight.ejectItemId = item:getID()
    BridgeGunfight.ejectItem = item
    BridgeGunfight.ejectDesc = desc
    BridgeGunfight.ejectFamily = desc.reloadFamily
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.ejectPerRound = perRound == true
    BridgeGunfight.ejectRoundsLeft = 0
    BridgeGunfight.ejectRoundTicks = nil
    BridgeGunfight.reloadFleeMoving = false
    BridgeGunfight.standoffMoving = false

    BridgeGunfight.state = "reload"
    applyReloadSpeed(body, U.reloadFactor())
    pcall(function() BridgeCallout.reloading(true) end)

    if perRound then
        local ticks = U.stageTicks(BridgeGunfight.unloadRoundTicks(desc))
        BridgeGunfight.ejectRoundsLeft = roundsNow
        BridgeGunfight.ejectRoundTicks = ticks
        if Bridge ~= nil and Bridge.mp then
            GF._.tellReload("eject", { itemId = item:getID(), itemType = item:getFullType(),
                available = roundsNow, perRound = true })
            BridgeGunfight.reloadStage = "wait"
            BridgeGunfight.reloadStageAt = Bridge.time or 0
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.reloadUntil = (Bridge.time or 0) + 300
        else
            setReloadStage(body, "unload", ticks, desc, desc.reloadFamily)
        end
        U.logf("manual unload start %s rounds=%d", tostring(desc.fullType), roundsNow)
        return true
    end

    local base = (desc.reloadFamily == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
    setReloadStage(body, "unload", U.stageTicks(base), desc, desc.reloadFamily)
    U.logf("manual eject start %s rounds=%d clip=%s", tostring(desc.fullType), roundsNow, tostring(clip))
    return true
end


function BridgeGunfight.resetAim(body, reason)
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.plantRequired = true
    BridgeGunfight.stationarySince = Bridge.time or 0
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.moving = false
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.info = "aim reset: " .. tostring(reason or "?")
    if body ~= nil then
        pcall(function() GF._.stopForAim(body) end)
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
    end
    U.log("aim reset: " .. tostring(reason or "?"))
end


function BridgeGunfight.interruptForFlee(body)
    pcall(function() BridgeGunfight.interruptReload(body, "flee", true) end)
    if BridgeGunfight.reposition ~= nil then
        pcall(function() U.stopReposition(body) end)
    end
    BridgeGunfight.reposition = nil
    BridgeGunfight.reposSide = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.target = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.plantRequired = false
    BridgeGunfight.moving = false
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.info = "flee"
    if body ~= nil then
        pcall(function() GF._.stopForAim(body) end)
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
    end
    U.log("interrupted for flee drawn=" .. tostring(BridgeGunfight.drawn))
end


local function beginReload(body, args)
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local external = args.external == true
    local base = tonumber(args.base) or tonumber(args.rounds) or 0
    local need = tonumber(args.needed) or 0
    if need < 0 then need = 0 end
    BridgeGunfight.reloadBaseRounds = base
    BridgeGunfight.reloadSavedRounds = base
    BridgeGunfight.reloadRoundsLeft = external and 1 or need
    BridgeGunfight.reloadNeed = need
    BridgeGunfight.reloadFamily = args.family or gun.reloadFamily
    BridgeGunfight.reloadVirtual = args.virtual == true
    BridgeGunfight.reloadClientAmmo = args.clientAmmo == true
    BridgeGunfight.reloadTaken = 0
    BridgeGunfight.noAmmoUntil = nil
    BridgeGunfight.rounds = base
    if BridgeGunfight.gunItem ~= nil then
        BridgeGunRules.setRounds(BridgeGunfight.gunItem, base, true)
    end
    GF._.clearAmmoPresence()
    BridgeGunfight.state = "reload"
    pcall(function() BridgeCallout.reloading(external) end)
    if external then
        local baseTicks = (gun.reloadFamily == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
        setReloadStage(body, "unload", U.stageTicks(baseTicks))
    else
        local per = RELOAD.ROUND_RIFLE
        if gun.reloadFamily == "shotgun" then per = RELOAD.ROUND_SHOTGUN
        elseif gun.reloadFamily == "revolver" then per = RELOAD.ROUND_REVOLVER end
        local total = gun.insertAll and (per * math.max(1, need)) or per
        setReloadStage(body, "load", U.stageTicks(total))
    end
    return true
end


function GF._.startReload(body, t, idle)
    if BridgeGunfight.reloadStage ~= nil then return true end
    if idle == true and BridgeGunfight.manualEjectHoldActive(BridgeGunfight.gunItem) then return false end
    if GF._.transferHoldsReload(body) then return false end
    if GF._.reloadBlocked(body) then return false end
    if BridgeGunfight.reloadDoneAt ~= nil and (Bridge.time or 0) - BridgeGunfight.reloadDoneAt < 30 then
        return false
    end
    local gun = BridgeGunfight.gun
    if gun == nil or body == nil then return false end
    local rounds = BridgeGunfight.rounds or 0
    if BridgeGunfight.gunItem ~= nil then
        local actual = BridgeGunRules.roundsOf(BridgeGunfight.gunItem)
        if actual ~= rounds then
            rounds = actual
            BridgeGunfight.rounds = actual
        end
    end
    local maxAmmo = math.max(1, tonumber(gun.maxAmmo) or 1)
    if rounds > 0 then
        if idle ~= true then return false end
        if gun.magazineType ~= nil or gun.hasClipProfile == true then
            if rounds > math.floor(maxAmmo * 0.25) then return false end
        elseif rounds >= maxAmmo then
            return false
        end
    end
    local available = 0
    local items = BridgeInventoryScan.items(body)
    local magazine, count = nil, 0
    if GF._.hasMagProfile(gun) then
        magazine, count = BridgeGunRules.findLoadedMagazine(body, gun, items)
    end
    local external = false
    if gun.magazineType ~= nil then
        if magazine == nil then return GF._.outOfAmmo(body) end
        if rounds > 0 and count <= rounds then return false end
        external = true
    elseif magazine ~= nil and count > 0 then
        if rounds > 0 and count <= rounds then return false end
        external = true
    end
    if external then
        BridgeGunfight.reloadMagId = magazine:getID()
        BridgeGunfight.reloadRoundsLeft = 1
        BridgeGunfight.reloadNeed = count
        available = count
    else
        local _, total = BridgeGunRules.findLooseRounds(body, gun, maxAmmo, items)
        if total <= 0 then return GF._.outOfAmmo(body) end
        available = math.min(total, math.max(1, maxAmmo - rounds))
        if available <= 0 then return false end
        BridgeGunfight.reloadMagId = nil
        BridgeGunfight.reloadRoundsLeft = available
        BridgeGunfight.reloadNeed = available
    end
    BridgeGunfight.reloadSavedRounds = rounds
    BridgeGunfight.reloadBaseRounds = rounds
    BridgeGunfight.reloadFamily = gun.reloadFamily
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.reloadStartedAt = Bridge.time
    applyReloadSpeed(body, U.reloadFactor())
    if Bridge ~= nil and Bridge.mp then
        BridgeGunfight.reloadStage = "wait"
        BridgeGunfight.reloadUntil = (Bridge.time or 0) + 180
        BridgeGunfight.state = "reload"
        GF._.tellReload("start", { rounds = available, available = available, external = external,
            idle = idle == true, saved = rounds })
    else
        if external then
            local base = (gun.reloadFamily == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
            setReloadStage(body, "unload", U.stageTicks(base))
        else
            local per = RELOAD.ROUND_RIFLE
            if gun.reloadFamily == "shotgun" then per = RELOAD.ROUND_SHOTGUN
            elseif gun.reloadFamily == "revolver" then per = RELOAD.ROUND_REVOLVER end
            local total = gun.insertAll and (per * math.max(1, available)) or per
            setReloadStage(body, "load", U.stageTicks(total))
        end
        pcall(function() BridgeCallout.reloading(external) end)
        BridgeGunfight.state = "reload"
    end
    U.logf("reload start %s family=%s need=%d rounds=%d", tostring(gun.fullType),
        tostring(gun.reloadFamily), available, BridgeGunfight.rounds or 0)
    return true
end

local function advanceReload(body)
    local stage = BridgeGunfight.reloadStage
    local gun = BridgeGunfight.gun
    if stage == nil or gun == nil then return false end
    local mp = Bridge ~= nil and Bridge.mp
    local virtual = mp and BridgeGunfight.reloadVirtual == true
    local clientAmmo = mp and BridgeGunfight.reloadClientAmmo == true
    if stage == "unload" then
        if not mp or virtual then
            local hasClip = false
            if BridgeGunfight.gunItem ~= nil then
                pcall(function() hasClip = BridgeGunfight.gunItem:isContainsClip() == true end)
            end
            if gun.magazineType ~= nil and (hasClip or (BridgeGunfight.reloadSavedRounds or 0) > 0) then
                local ejected = false
                if BridgeGunRules.gunsmith ~= nil and BridgeGunfight.gunItem ~= nil then
                    ejected = BridgeGunRules.gunsmith.ejectMagazine(body, BridgeGunfight.gunItem) == true
                end
                if not ejected then
                    local stashed = BridgeGunRules.stashMagazine(body, gun, BridgeGunfight.reloadSavedRounds or 0, nil, nil, BridgeGunfight.gunItem)
                    if stashed ~= nil then
                        U.log(string.format("reload: ejected magazine id=%s rounds=%d",
                            tostring(stashed:getID()), BridgeGunRules.roundsOf(stashed)))
                    end
                end
            end
            if BridgeGunfight.gunItem ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, 0, false)
                BridgeGunRules.ggsSyncCount(BridgeGunfight.gunItem)
            end
            BridgeGunfight.rounds = 0
            GF._.clearAmmoPresence()
        end
        local base = (gun.reloadFamily == "rifle") and RELOAD.LOAD_RIFLE or RELOAD.LOAD_HANDGUN
        setReloadStage(body, "load", U.stageTicks(base))
        return true
    end
    if stage == "load" then
        if BridgeGunfight.reloadMagId ~= nil and GF._.hasMagProfile(gun) then
            if not mp or virtual then
                local magazine = nil
                if BridgeGunfight.reloadMagId ~= nil then
                    pcall(function() magazine = BridgeGunRules.findItemById(body, BridgeGunfight.reloadMagId) end)
                end
                if magazine == nil then
                    GF._.cancelReload(body, "magazine gone")
                    return GF._.outOfAmmo(body)
                end
                local magId, magRounds, magCap, magType = nil, 0, 0, nil
                pcall(function() magId = magazine:getID() end)
                pcall(function() magType = magazine:getFullType() end)
                pcall(function() magCap = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
                local isClip = type(gun.clipSet) == "table" and magType ~= nil and gun.clipSet[magType] == true
                magRounds = BridgeGunRules.roundsOf(magazine)
                BridgeGunfight.rounds = BridgeGunRules.insertMagazine(body, BridgeGunfight.gunItem, magazine, gun)
                if not isClip and magCap > 0 then
                    BridgeGunfight.maxAmmo = magCap
                    if gun ~= nil then gun.maxAmmo = magCap end
                    if BridgeGunfight.gunItem ~= nil then
                        pcall(function() BridgeGunfight.gunItem:setMaxAmmo(magCap) end)
                    end
                end
                if not isClip and magType ~= nil then
                    if gun ~= nil then gun.magazineType = magType end
                    if BridgeGunfight.gunItem ~= nil then
                        pcall(function() BridgeGunfight.gunItem:setMagazineType(magType) end)
                    end
                end
                if BridgeGunfight.gunItem ~= nil and BridgeGunRules.refreshStats ~= nil then
                    BridgeGunRules.refreshStats(gun, BridgeGunfight.gunItem)
                    BridgeGunfight.maxAmmo = tonumber(gun.maxAmmo) or BridgeGunfight.maxAmmo
                end
                U.logf("reload: inserted magazine id=%s type=%s rounds=%d cap=%d",
                    tostring(magId), tostring(magType or "-"), magRounds, magCap)
                GF._.clearAmmoPresence()
            end
            BridgeGunfight.reloadMagId = nil
            local base = (gun.reloadFamily == "rifle") and RELOAD.RACK_RIFLE or RELOAD.RACK_HANDGUN
            setReloadStage(body, "rack", U.stageTicks(base))
            return true
        end
        local got = 0
        local removedAmmo, removedType = nil, nil
        if not mp or clientAmmo then
            local removed = BridgeGunRules.removeOneLooseRound(body, gun)
            if removed == nil then
                GF._.cancelReload(body, "no rounds left")
                return GF._.outOfAmmo(body)
            end
            pcall(function() removedType = removed:getFullType() end)
            pcall(function() removedAmmo = removed:getAmmoType() end)
            got = 1
            if BridgeGunRules.gunsmith ~= nil and BridgeGunfight.gunItem ~= nil and type(removedType) == "string" then
                BridgeGunRules.gunsmith.addInternalRound(BridgeGunfight.gunItem, removedType)
            end
            BridgeGunfight.rounds = (BridgeGunfight.rounds or 0) + 1
            BridgeGunfight.reloadTaken = (BridgeGunfight.reloadTaken or 0) + 1
            GF._.clearAmmoPresence()
            if mp then U.tellLoadOne(removed) end
        else
            got = 1
        end
        BridgeGunfight.reloadRoundsLeft = math.max(0, (BridgeGunfight.reloadRoundsLeft or 0) - got)
        if BridgeSkills ~= nil and got > 0 then
            pcall(function() BridgeSkills.add("Reloading", got, "round") end)
        end
        local maxAmmo = tonumber(BridgeGunfight.maxAmmo) or 0
        if maxAmmo > 0 and BridgeGunfight.rounds > maxAmmo then BridgeGunfight.rounds = maxAmmo end
        if (not mp or clientAmmo) and BridgeGunfight.gunItem ~= nil then
            if removedAmmo ~= nil then
                pcall(function() BridgeGunfight.gunItem:setAmmoType(removedAmmo) end)
            end
            BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds or 0, true)
            if BridgeGunRules.refreshStats ~= nil then
                BridgeGunRules.refreshStats(gun, BridgeGunfight.gunItem)
            end
            if type(removedType) == "string" then
                BridgeGunRules.ggsInsertLoadedRound(BridgeGunfight.gunItem, removedType)
            end
        end
        if BridgeGunfight.reloadRoundsLeft > 0 then
            local per = RELOAD.ROUND_RIFLE
            if gun.reloadFamily == "shotgun" then per = RELOAD.ROUND_SHOTGUN
            elseif gun.reloadFamily == "revolver" then per = RELOAD.ROUND_REVOLVER end
            setReloadStage(body, "load", U.stageTicks(per))
            return true
        end
        if (not mp or clientAmmo) and BridgeGunfight.rounds <= 0 then
            GF._.cancelReload(body, "no rounds loaded")
            return GF._.outOfAmmo(body)
        end
        if mp and not virtual and got <= 0 then
            GF._.cancelReload(body, "no rounds loaded")
            return GF._.outOfAmmo(body)
        end
        local base = (gun.reloadFamily == "rifle_nomag") and RELOAD.RACK_RIFLE or RELOAD.RACK_HANDGUN
        if gun.reloadFamily == "shotgun" or gun.reloadFamily == "revolver" then base = RELOAD.RACK_HANDGUN end
        setReloadStage(body, "rack", U.stageTicks(base))
        return true
    end
    if stage == "rack" then
        return finishReload(body)
    end
    return finishReload(body)
end

function BridgeGunfight.finishManualEject(body)
    local item = nil
    if body ~= nil and BridgeGunfight.ejectItemId ~= nil then
        pcall(function() item = BridgeGunRules.findItemById(body, BridgeGunfight.ejectItemId) end)
    end
    if item == nil and handAlive(BridgeGunfight.ejectItem) then item = BridgeGunfight.ejectItem end
    local isAssigned = item ~= nil and BridgeGunfight.assignedId ~= nil
        and item:getID() == BridgeGunfight.assignedId
    if item == nil then
        U.log("manual eject: gun gone")
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
        BridgeGunfight.ejectPerRound = false
        BridgeGunfight.ejectRoundsLeft = 0
        BridgeGunfight.ejectRoundTicks = nil
        BridgeGunfight.reloadStage = nil
        BridgeGunfight.reloadStageAt = nil
        BridgeGunfight.reloadStageTicks = 0
        BridgeGunfight.reloadUntil = nil
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        GF._.clearReloadSpeed(body)
        U.clearBump(body)
        return false
    end

    if BridgeGunfight.ejectPerRound then
        local mp = Bridge ~= nil and Bridge.mp == true
        if not mp then
            local guard = 0
            while guard < 64 do
                local leftover = nil
                pcall(function() leftover = BridgeGunRules.roundsOf(item) end)
                if (tonumber(leftover) or 0) <= 0 then break end
                local roundItem = nil
                pcall(function() roundItem = BridgeGunRules.popGunRound(body, item) end)
                if roundItem == nil then break end
                BridgeGunRules.placeItem(body, roundItem)
                guard = guard + 1
            end
            if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
            if BridgeGunRules.roundsOf(item) > 0 then BridgeGunRules.setRounds(item, 0, false) end
            BridgeGunRules.ggsSyncCount(item)
        end
        if mp then
            GF._.tellReload("ejectDone", { itemId = item:getID(), perRound = true })
        elseif isAssigned then
            BridgeGunfight.rounds = 0
            GF._.clearAmmoPresence()
            BridgeGunfight.manualEjectHold = true
            BridgeGunfight.manualEjectGunId = item:getID()
            BridgeGunfight.manualEjectMagId = nil
            BridgeGunfight.manualEjectAt = Bridge.time or 0
        end
        U.logf("manual unload done %s rounds=%d assigned=%s",
            tostring(BridgeGunfight.ejectDesc and BridgeGunfight.ejectDesc.fullType or "?"),
            BridgeGunRules.roundsOf(item), tostring(isAssigned))
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
        BridgeGunfight.ejectPerRound = false
        BridgeGunfight.ejectRoundsLeft = 0
        BridgeGunfight.ejectRoundTicks = nil
        BridgeGunfight.reloadStage = nil
        BridgeGunfight.reloadStageAt = nil
        BridgeGunfight.reloadStageTicks = 0
        BridgeGunfight.reloadUntil = nil
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        GF._.clearReloadSpeed(body)
        U.clearBump(body)
        return false
    end

    local rounds = BridgeGunRules.roundsOf(item)
    local ammoList = BridgeGunRules.ammoListOf(item)
    local magId = nil

    local desc = BridgeGunfight.ejectMagDesc(item, BridgeGunfight.ejectDesc)
    local ejected = false
    if BridgeGunRules.gunsmith ~= nil then
        pcall(function() ejected = BridgeGunRules.gunsmith.ejectMagazine(body, item) == true end)
    end
    local magazine = nil
    if not ejected then
        magazine = BridgeGunRules.stashMagazine(body, desc, rounds, nil, ammoList, item)
    end
    if magazine ~= nil then magId = magazine:getID() end
    if ejected or magazine ~= nil then
        BridgeGunRules.setRounds(item, 0, false)
        BridgeGunRules.ggsSyncCount(item)
        if isAssigned then
            BridgeGunfight.rounds = 0
            GF._.clearAmmoPresence()
        end
        U.logf("manual eject done %s rounds=%d mag=%s", tostring(desc.fullType), rounds, tostring(magId or "-"))
        if isAssigned then
            BridgeGunfight.manualEjectHold = true
            BridgeGunfight.manualEjectGunId = item:getID()
            BridgeGunfight.manualEjectMagId = magId
            BridgeGunfight.manualEjectAt = Bridge.time or 0
            if Bridge ~= nil and Bridge.mp then
                local fullType = (BridgeGunfight.gun and BridgeGunfight.gun.fullType) or desc.fullType
                GF._.tellServer(fullType, BridgeGunfight.assignedId, 0)
            end
        end
    else
        U.log("manual eject failed: no magazine created")
    end

    BridgeGunfight.ejectOnly = false
    BridgeGunfight.ejectItemId = nil
    BridgeGunfight.ejectItem = nil
    BridgeGunfight.ejectDesc = nil
    BridgeGunfight.ejectFamily = nil
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.state = "idle"
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    GF._.clearReloadSpeed(body)
    U.clearBump(body)
    return false
end


local function reloadMoving()
    if BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving then return true end
    if BridgeMove == nil or BridgeMove.redMoving ~= true then return false end
    if Bridge == nil or Bridge.mode ~= "follow" then return false end
    return BridgeFight == nil or BridgeFight.target == nil
end

function GF._.reloadTick(body)
    if BridgeGunfight.reloadStage == nil then return false end
    if BridgeGunfight.ejectOnly then
        if BridgeGunfight.reloadStage == "wait" then
            if (Bridge.time or 0) >= (BridgeGunfight.reloadUntil or 0) then
                GF._.cancelReload(body, "server eject timeout")
                return false
            end
            return true
        end
        local done = U.actionElapsed(BridgeGunfight.reloadStageAt, BridgeGunfight.reloadStageTicks)
        if not done then
            local fin = false
            local okFin, finVal = pcall(body.getVariableBoolean, body, FIRE.VAR)
            if okFin then fin = finVal == true end
            if fin then done = true end
        end
        if not done then
            if not reloadMoving() then
                GF._.maintenancePlant(body, U.bumpName(BridgeGunfight.reloadStage,
                    BridgeGunfight.ejectFamily or BridgeGunfight.reloadFamily,
                    GF._.isBowGun(BridgeGunfight.ejectDesc or BridgeGunfight.gun)))
            end
            return true
        end
        if BridgeGunfight.ejectPerRound then
            local item = nil
            if BridgeGunfight.ejectItemId ~= nil then
                pcall(function() item = BridgeGunRules.findItemById(body, BridgeGunfight.ejectItemId) end)
            end
            if item == nil and handAlive(BridgeGunfight.ejectItem) then item = BridgeGunfight.ejectItem end
            if item == nil then
                GF._.cancelReload(body, "unload: gun gone")
                return false
            end
            local isAssigned = BridgeGunfight.assignedId ~= nil
                and item:getID() == BridgeGunfight.assignedId
            local remaining = 0
            if Bridge ~= nil and Bridge.mp then
                pcall(function()
                    sendClientCommand(BridgeData.owner(), "Bridge", "gunUnloadOne", { itemId = item:getID() })
                end)
                remaining = math.max(0, (tonumber(BridgeGunfight.ejectRoundsLeft) or 0) - 1)
                if isAssigned then
                    BridgeGunfight.rounds = math.max(0, (tonumber(BridgeGunfight.rounds) or 0) - 1)
                    GF._.clearAmmoPresence()
                end
            else
                local roundItem, left = BridgeGunRules.popGunRound(body, item)
                if roundItem == nil then
                    GF._.cancelReload(body, "unload: no round")
                    return false
                end
                BridgeGunRules.placeItem(body, roundItem)
                if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
                remaining = tonumber(left) or 0
                if isAssigned then
                    BridgeGunfight.rounds = remaining
                    GF._.clearAmmoPresence()
                end
                U.logf("manual unload round %s left=%d", tostring(roundItem:getFullType()), remaining)
            end
            BridgeGunfight.ejectRoundsLeft = remaining
            if remaining > 0 then
                local ticks = tonumber(BridgeGunfight.ejectRoundTicks) or 0
                if ticks <= 0 then
                    ticks = U.stageTicks(BridgeGunfight.unloadRoundTicks(BridgeGunfight.ejectDesc))
                    BridgeGunfight.ejectRoundTicks = ticks
                end
                setReloadStage(body, "unload", ticks, BridgeGunfight.ejectDesc, BridgeGunfight.ejectFamily)
                return true
            end
            return BridgeGunfight.finishManualEject(body)
        end
        return BridgeGunfight.finishManualEject(body)
    end
    if BridgeGunfight.reloadStage == "wait" then
        if (Bridge.time or 0) >= (BridgeGunfight.reloadUntil or 0) then
            GF._.cancelReload(body, "server start timeout")
            return false
        end
        return true
    end
    local done = U.actionElapsed(BridgeGunfight.reloadStageAt, BridgeGunfight.reloadStageTicks)
    if not done then
        local fin = false
        local okFin, finVal = pcall(body.getVariableBoolean, body, FIRE.VAR)
        if okFin then fin = finVal == true end
        if fin then done = true end
    end
    if not done then
        if not reloadMoving() then
            GF._.maintenancePlant(body, U.bumpName(BridgeGunfight.reloadStage, BridgeGunfight.reloadFamily,
                GF._.isBowGun(BridgeGunfight.gun)))
        end
        return true
    end
    if Bridge ~= nil and Bridge.verbose and BridgeGunfight.reloadStageAt ~= nil then
        local real = (Bridge.time or 0) - BridgeGunfight.reloadStageAt
        U.vlog(string.format("reload stage %s done real=%.1f eff=%.1f",
            tostring(BridgeGunfight.reloadStage), real, real * U.speedMult()))
    end
    return advanceReload(body)
end


function BridgeGunfight.fastForwardTick(body)
    if Bridge == nil or Bridge.mp or body == nil then return false end
    if BridgeGunfight.body ~= nil and BridgeGunfight.body ~= body then return false end
    if BridgeGunfight.reloadStage ~= nil then
        if BridgeGunfight.reloadStage == "wait" then return false end
        return GF._.reloadTick(body)
    end
    if BridgeGunfight.ammoItem ~= nil then
        return GF._.ammoOpenTick(body)
    end
    if BridgeGunfight.magCareStage ~= nil then
        return GF._.advanceMagCare(body, BridgeGunfight.magCareDesc or BridgeGunfight.gun)
    end
    return false
end



function BridgeGunfight.onReloadResult(args)
    if type(args) ~= "table" then return end
    local action = tostring(args.action or "")
    if args.ok == false then
        local why = tostring(args.why or "?")
        U.log("reload rejected: " .. why)
        BridgeGunfight.info = "reload rejected: " .. why
        if action == "eject" or action == "ejectDone" then
            BridgeGunfight.ejectOnly = false
            BridgeGunfight.ejectItemId = nil
            BridgeGunfight.ejectItem = nil
            BridgeGunfight.ejectDesc = nil
            BridgeGunfight.ejectFamily = nil
            BridgeGunfight.ejectApplied = false
            BridgeGunfight.ejectPerRound = false
            BridgeGunfight.ejectRoundsLeft = 0
            BridgeGunfight.ejectRoundTicks = nil
            BridgeGunfight.reloadStage = nil
            BridgeGunfight.reloadStageAt = nil
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.reloadUntil = nil
            BridgeGunfight.state = "idle"
            if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
            return
        end
        if action == "start" then
            BridgeGunfight.reloadStage = nil
            BridgeGunfight.reloadUntil = nil
            BridgeGunfight.reloadStageAt = nil
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.reloadMagId = nil
            BridgeGunfight.reloadRoundsLeft = 0
            BridgeGunfight.reloadNeed = 0
            BridgeGunfight.reloadVirtual = false
            GF._.clearReloadSpeed(BridgeGunfight.body)
            if why == "not empty" then
                BridgeGunfight.reloadMissingCount = 0
                BridgeGunfight.suspended = false
                BridgeGunfight.noAmmoUntil = nil
                BridgeGunfight.recheckAt = nil
                BridgeGunfight.canMelee = false
                BridgeGunfight.meleeFallback = false
                BridgeGunfight.stance = "gun"
                BridgeGunfight.state = "idle"
                if BridgeGunfight.gunItem ~= nil then
                    BridgeGunfight.rounds = BridgeGunRules.roundsOf(BridgeGunfight.gunItem)
                end
                BridgeGunfight.info = "reload skipped: gun already loaded"
            elseif why == "no magazine" or why == "no ammo" then
                pcall(function() GF._.outOfAmmo(BridgeGunfight.body) end)
                BridgeGunfight.noAmmoUntil = (Bridge.time or 0) + 180
            else
                BridgeGunfight.canMelee = true
                BridgeGunfight.suspended = true
                local wait = 180
                if why == "gun missing" or why == "no primary gun" then
                    BridgeGunfight.reloadMissingCount = (BridgeGunfight.reloadMissingCount or 0) + 1
                    if BridgeGunfight.reloadMissingCount >= 3 then
                        BridgeGunfight.unassign(BridgeGunfight.body, "server cannot find gun")
                        BridgeGunfight.canMelee = true
                        return
                    end
                    wait = 600
                else
                    BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
                end
                BridgeGunfight.recheckAt = (Bridge.time or 0) + wait
                if BridgeGunfight.gunItem ~= nil then
                    BridgeGunfight.rounds = BridgeGunRules.roundsOf(BridgeGunfight.gunItem)
                end
                pcall(function() BridgeGunfight.stow(BridgeGunfight.body) end)
                BridgeGunfight.state = "idle"
                U.log("reload backoff " .. why .. " " .. tostring(wait))
            end
        end
        return
    end
    if action == "eject" then
        if BridgeGunfight.ejectOnly then
            local family = args.family
            if family == nil then family = BridgeGunfight.ejectFamily or "handgun" end
            BridgeGunfight.ejectFamily = family
            local ticks = nil
            if BridgeGunfight.ejectPerRound then
                local desc = BridgeGunfight.ejectDesc
                if type(desc) ~= "table" then
                    desc = { reloadFamily = family }
                end
                ticks = U.stageTicks(BridgeGunfight.unloadRoundTicks(desc))
                BridgeGunfight.ejectRoundTicks = ticks
            else
                local base = (tostring(family) == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
                ticks = U.stageTicks(base)
            end
            BridgeGunfight.reloadStage = "unload"
            BridgeGunfight.reloadStageAt = Bridge.time or 0
            BridgeGunfight.reloadStageTicks = ticks
            BridgeGunfight.reloadUntil = (Bridge.time or 0) + (ticks / U.speedMult())
            BridgeGunfight.state = "reload"
            BridgeGunfight.info = "manual eject running"
        end
        return
    end
    if action == "ejectDone" then
        local ejectedId = tonumber(args.itemId) or BridgeGunfight.ejectItemId
        local wasAssigned = ejectedId ~= nil and BridgeGunfight.assignedId ~= nil
            and ejectedId == BridgeGunfight.assignedId
        if wasAssigned then
            local finalRounds = 0
            if args.perRound == true or BridgeGunfight.ejectPerRound == true then
                finalRounds = math.max(0, math.floor(tonumber(args.rounds) or 0))
            end
            BridgeGunfight.rounds = finalRounds
            GF._.clearAmmoPresence()
            BridgeGunfight.manualEjectHold = true
            BridgeGunfight.manualEjectGunId = BridgeGunfight.assignedId
            BridgeGunfight.manualEjectMagId = tonumber(args.magId)
            BridgeGunfight.manualEjectAt = Bridge.time or 0
        end
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
        BridgeGunfight.ejectPerRound = false
        BridgeGunfight.ejectRoundsLeft = 0
        BridgeGunfight.ejectRoundTicks = nil
        BridgeGunfight.reloadStage = nil
        BridgeGunfight.reloadStageAt = nil
        BridgeGunfight.reloadStageTicks = 0
        BridgeGunfight.reloadUntil = nil
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        U.logf("manual eject result rounds=%d assigned=%s",
            math.floor(tonumber(args.rounds) or 0), tostring(wasAssigned))
        return
    end
    if action == "complete" then
        BridgeGunfight.canMelee = false
        BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
        BridgeGunfight.reloadVirtual = false
        if args.rounds ~= nil then
            BridgeGunfight.rounds = math.max(0, math.floor(tonumber(args.rounds) or 0))
            if BridgeGunfight.gunItem ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds, true)
            end
        end
        BridgeGunfight.suspended = false
        BridgeGunfight.lowSaid = false
        BridgeGunfight.magLowSaid = false
        BridgeGunfight.info = string.format("reload result rounds=%d", BridgeGunfight.rounds or 0)
    elseif action == "start" then
        BridgeGunfight.canMelee = false
        BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
        BridgeGunfight.reloadTotal = tonumber(args.total) or 0
        if args.base == nil then args.base = BridgeGunfight.reloadBaseRounds or 0 end
        if args.needed == nil then args.needed = BridgeGunfight.reloadNeed or 0 end
        if args.external == nil then
            args.external = GF._.hasMagProfile(BridgeGunfight.gun)
        end
        if BridgeGunfight.reloadStage == "wait" then
            beginReload(BridgeGunfight.body, args)
        end
        BridgeGunfight.info = string.format("reload requested need=%d base=%d",
            tonumber(args.needed) or 0, tonumber(args.base) or 0)
    end
end
