-------------------------------------------------
-- RPG_Server_WeaponEnhance.lua (SERVER)
-- Routed by RPG_Server_Commands.lua
-- Provides:
--   M.EnhanceWeapon(player, args)
--   M.SoulImbueWeapon(player, args)
-------------------------------------------------

local M = {}
local MODULE = "RPGSkillTree"

-- ✅ 강화 재료(피)
local BLOOD_ITEM_FULLTYPE = "RPGSkillTree.Evil_Blood"
-- ✅ 제물 아이템(고정)
local SACRIFICE_ITEM_FULLTYPE = "RPGSkillTree.Evil_Sacrifice"
-- ✅ 영혼 주입 재료
local SOUL_ITEM_FULLTYPE = "RPGSkillTree.Evil_Soul"

-------------------------------------------------
-- ✅ 말풍선(로컬라이징) 키들
-------------------------------------------------
local TXT = {
    NoSacrifice        = "UI_RPG_Enhance_NoSacrifice",
    AlreadyMax         = "UI_RPG_Enhance_AlreadyMax",
    NotEnoughBlood     = "UI_RPG_Enhance_NotEnoughBlood",

    Success_Normal     = "UI_RPG_Enhance_Success_Normal",
    Success_Sacrifice  = "UI_RPG_Enhance_Success_Sacrifice",
    Fail_Down          = "UI_RPG_Enhance_Fail_Down",
    Fail_Protected     = "UI_RPG_Enhance_Fail_Protected",

    Soul_NoSoul        = "UI_RPG_Soul_NoSoul",
    Soul_Fail          = "UI_RPG_Soul_Fail",
    Soul_Success       = "UI_RPG_Soul_Success",

    BroadcastSuccess   = "UI_RPG_Enhance_BroadcastSuccess",
}

-------------------------------------------------
-- ✅ 강화 보너스 테이블 (Lv 1~30) - REBALANCED
-------------------------------------------------
local EnhanceTable = {
    [1]  = { dmg  = 1.03 },
    [2]  = { dura = 1.03 },
    [3]  = { dmg  = 1.03 },
    [4]  = { dura = 1.03 },
    [5]  = { range = 1.05 },

    [6]  = { dmg  = 1.03 },
    [7]  = { dura = 1.03 },
    [8]  = { dmg  = 1.03 },
    [9]  = { dura = 1.03 },
    [10] = { range = 1.10, maxHit = 1 },

    [11] = { dmg  = 1.03 },
    [12] = { dura = 1.03 },
    [13] = { dmg  = 1.03 },
    [14] = { dura = 1.03 },
    [15] = { range = 1.05 },

    [16] = { dmg  = 1.03 },
    [17] = { dura = 1.03 },
    [18] = { dmg  = 1.03 },
    [19] = { dura = 1.03 },
    [20] = { range = 1.10, maxHit = 1 },

    [21] = { dmg  = 1.03 },
    [22] = { dura = 1.03 },
    [23] = { dmg  = 1.03 },
    [24] = { dura = 1.03 },
    [25] = { range = 1.05 },

    [26] = { dmg  = 1.03 },
    [27] = { dura = 1.03 },
    [28] = { dmg  = 1.03 },
    [29] = { dura = 1.03 },
    [30] = { range = 1.15, maxHit = 1 },
}

-------------------------------------------------
-- ✅ 강화 확률 테이블 (목표 강화레벨 기준)
-------------------------------------------------
local EnhanceChance = {
    [1]=1.0,[2]=1.0,[3]=1.0,[4]=1.0,[5]=1.0,
    [6]=0.90,[7]=0.90,
    [8]=0.80,[9]=0.80,
    [10]=0.70,[11]=0.70,
    [12]=0.60,[13]=0.60,
    [14]=0.50,[15]=0.50,
    [16]=0.40,[17]=0.40,
    [18]=0.30,[19]=0.30,
    [20]=0.20,[21]=0.20,
    [22]=0.10,[23]=0.10,
    [24]=0.05,[25]=0.05,
    [26]=0.03,[27]=0.03,
    [28]=0.01,[29]=0.01,
    [30]=0.005,
}

-------------------------------------------------
-- ✅ 강화 필요 피 개수(목표 강화레벨 기준)
-------------------------------------------------
local function getRequiredBlood(targetLevel)
    targetLevel = tonumber(targetLevel) or 0
    if targetLevel <= 0 then return 0 end
    if targetLevel <= 2 then return 5 end
    if targetLevel <= 4 then return 10 end
    if targetLevel <= 6 then return 15 end
    if targetLevel <= 8 then return 20 end
    if targetLevel <= 10 then return 30 end
    if targetLevel <= 12 then return 40 end
    if targetLevel <= 14 then return 50 end
    if targetLevel <= 16 then return 60 end
    if targetLevel <= 18 then return 70 end
    if targetLevel <= 20 then return 80 end
    if targetLevel <= 22 then return 90 end
    return 100
end

local function safeCall(fn)
    local ok, res = pcall(fn)
    return ok, res
end

local function isMeleeWeapon(item)
    if not item then return false end
    if not instanceof or not instanceof(item, "HandWeapon") then return false end
    if item.isRanged and item:isRanged() then return false end
    return true
end

-- B42: include vanilla firearms and RPGSkillTree-owned firearms,
-- but not third-party ranged mod weapons, thrown weapons, or no-ammo items.
local function isSupportedFirearm(item)
    if not item or not instanceof or not instanceof(item, "HandWeapon") then return false end
    if not item.isRanged or not item:isRanged() then return false end
    local ft = item.getFullType and item:getFullType() or ""
    if type(ft) ~= "string" then return false end
    -- The mod's legendary revolver uses RPGSkillTree.Revolver_Legendary,
    -- not Base.*.  Accept mod-owned firearms as well as vanilla guns, but
    -- do not change eligibility for third-party modded ranged weapons.
    local moduleName = ft:lower():match("^([^%.:]+)[%.:]")
    if moduleName ~= "base" and moduleName ~= "rpgskilltree" then return false end
    if not item.getAmmoType then return false end
    -- Build 42.21 getAmmoType() returns a Java AmmoType object, not a Lua string.
    -- Resolve the registered item key; also accept the legacy string form.
    local ok, ammo = pcall(function() return item:getAmmoType() end)
    if not ok or ammo == nil then return false end
    local ammoKey = nil
    if type(ammo) == "string" then
        ammoKey = ammo
    else
        local keyOK, key = pcall(function() return ammo:getItemKey() end)
        if keyOK and key ~= nil then ammoKey = tostring(key) end
    end
    if not ammoKey then return false end
    local lowerKey = ammoKey:lower()
    return lowerKey ~= "" and lowerKey ~= "none"
        and lowerKey ~= "null" and lowerKey ~= "base.none"
        and lowerKey ~= "base.null"
end

local function isEnhanceableWeapon(item)
    return isMeleeWeapon(item) or isSupportedFirearm(item)
end

-------------------------------------------------
-- ✅ 로컬라이징 헬퍼
-------------------------------------------------
local function tr(key, fallback)
    if getText then
        local t = getText(key)
        if t and t ~= "" and t ~= key then
            return t
        end
    end
    return fallback or key
end

-- B42's getText formats translation placeholders immediately. Always pass
-- the replacement values in the getText call to avoid translation warnings.
local function fmtText(key, fallback, ...)
    if getText then
        local ok, value = pcall(getText, key, ...)
        if ok and type(value)=="string" and value~=key and value~="" then return value end
    end
    local ok, value = pcall(string.format, fallback, ...)
    return ok and value or fallback
end

-------------------------------------------------
-- 서버 -> 클라 말풍선 보내기
-------------------------------------------------
local function sayToPlayer(player, text)
    if not player or not text then return end
    if sendServerCommand then
        sendServerCommand(player, MODULE, "EnhanceSay", { text = tostring(text) })
    end
end

local function sayToAllPlayers(text, textKey, textArg)   -- 1.0.3: key + number for each client's language
    if not text or text == "" then return end
    if not sendServerCommand then return end
    local plist = getOnlinePlayers and getOnlinePlayers() or nil
    if not plist then return end

    for i = 0, plist:size() - 1 do
        local p = plist:get(i)
        if p then
            sendServerCommand(p, MODULE, "EnhanceSay", { text = tostring(text), textKey = textKey, textArg = textArg })
        end
    end
end

-------------------------------------------------
-- ✅ UI 결과 패킷 전송
-------------------------------------------------
local function sendEnhanceResult(player, item, success, oldLv, newLv, targetLv, mode, reason)
    if not sendServerCommand or not player then return end
    local itemId = (item and item.getID and item:getID()) or nil
    sendServerCommand(player, MODULE, "EnhanceResult", {
        itemId   = itemId,
        success  = success and true or false,
        oldLv    = tonumber(oldLv) or 0,
        newLv    = tonumber(newLv) or 0,
        targetLv = tonumber(targetLv) or 0,
        mode     = mode or "normal",
        reason   = reason or "",
    })
end

-------------------------------------------------
-- ✅ MP 싱크(업데이트) 헬퍼
-------------------------------------------------
local function syncWeaponToClients(player, item)
    if not player or not item then return end

    if player.syncHandWeaponFields then safeCall(function() player:syncHandWeaponFields(item) end) end
    if player.syncItemFields then safeCall(function() player:syncItemFields(item) end) end
    if player.syncItemModData then safeCall(function() player:syncItemModData(item) end) end
    if item.transmitModData then safeCall(function() item:transmitModData() end) end

    -- B42 multiplayer can leave the owner's existing inventory item with the old
    -- HandWeapon fields until a drop/re-pickup. Send an authoritative, *absolute*
    -- snapshot to its owner; never remove/recreate the weapon or touch attachments.
    -- SP already edits the very same InventoryItem in memory, so leave SP alone.
    if type(isServer) ~= "function" or not isServer() or not sendServerCommand then return end
    if not item.getID or not item.getFullType then return end

    local function num(method)
        if not item[method] then return nil end
        local ok, value = safeCall(function() return item[method](item) end)
        if ok and type(value) == "number" and value == value
            and value > -1000000000 and value < 1000000000 then return value end
        return nil
    end
    local md = item.getModData and item:getModData() or nil
    local snapshot = {
        itemId = item:getID(),
        fullType = item:getFullType(),
        level = md and (tonumber(md.RPGEnhanceLevel) or 0) or 0,
        name = item.getName and item:getName() or nil,
        originalName = md and md.RPGOriginalName or nil,
        baseSaved = md and md.RPGEnhanceBaseSaved == true or false,
        minDamage = num("getMinDamage"),
        maxDamage = num("getMaxDamage"),
        conditionMax = num("getConditionMax"),
        condition = num("getCondition"),
        maxRange = num("getMaxRange"),
        weaponLength = num("getWeaponLength"),
        maxHitCount = num("getMaxHitCount"),
        sharpness = num("getSharpness") or num("getSharpnessMod"),
        headCondition = num("getHeadCondition"),
    }
    -- The item info screen needs the original base values as well as the live stats.
    if md then
        for _, field in ipairs({
            "RPG_BaseMinDamage", "RPG_BaseMaxDamage", "RPG_BaseConditionMax",
            "RPG_BaseMaxRange", "RPG_BaseWeaponLength", "RPG_BaseMaxHitCount",
            "RPG_BaseSharpness", "RPG_BaseHeadCondition"
        }) do
            local value = md[field]
            if type(value) == "number" and value == value then
                snapshot[field] = value
            end
        end
    end
    sendServerCommand(player, MODULE, "EnhanceItemSnapshot", snapshot)
end

local function syncRemoveItem(inv, it)
    if not inv or not it then return end
    if sendRemoveItemFromContainer then
        safeCall(function() sendRemoveItemFromContainer(inv, it) end)
    end
end

local function syncAddItem(inv, it)
    if not inv or not it then return end
    if sendAddItemToContainer then
        safeCall(function() sendAddItemToContainer(inv, it) end)
    end
end

-------------------------------------------------
-- 인벤에서 itemId로 찾기 (MP SAFE)
-------------------------------------------------
local function findItemByIdInInventory(player, itemId)
    if not player or not itemId then return nil end
    local inv = player:getInventory()
    if not inv then return nil end
    local items = inv:getItems()
    if not items then return nil end

    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it and it.getID and it:getID() == itemId then
            return it
        end
    end
    return nil
end

-------------------------------------------------
-- 이름 "원래이름 +N" 만들기
-------------------------------------------------
local function stripPlusSuffix(name)
    if type(name) ~= "string" then return name end
    name = name:gsub("%s%+%d+$", "")
    name = name:gsub("%s%+$", "")
    return name
end

local function applyNamePlus(item, level)
    if not item or not item.getName or not item.setName then return end
    local md = item:getModData()
    if md then
        if type(md.RPGOriginalName) ~= "string" or md.RPGOriginalName == "" then
            md.RPGOriginalName = stripPlusSuffix(item:getName() or "")
        end
        item:setName(string.format("%s +%d", md.RPGOriginalName, level))
    else
        local base = stripPlusSuffix(item:getName() or "")
        item:setName(string.format("%s +%d", base, level))
    end
end

-------------------------------------------------
-- Sharpness / HeadCondition getter/setter 방어
-------------------------------------------------
local function getSharpness(item)
    if not item then return nil end
    if item.getSharpness then
        local ok, v = safeCall(function() return item:getSharpness() end)
        if ok and type(v) == "number" then return v end
    end
    if item.getSharpnessMod then
        local ok, v = safeCall(function() return item:getSharpnessMod() end)
        if ok and type(v) == "number" then return v end
    end
    return nil
end

local function setSharpness(item, v)
    if not item or type(v) ~= "number" then return false end
    if item.setSharpness then
        local ok = safeCall(function() item:setSharpness(v) end)
        if ok then return true end
    end
    if item.setSharpnessMod then
        local ok = safeCall(function() item:setSharpnessMod(v) end)
        if ok then return true end
    end
    return false
end

local function getHeadCondition(item)
    if not item then return nil end
    if item.getHeadCondition then
        local ok, v = safeCall(function() return item:getHeadCondition() end)
        if ok and type(v) == "number" then return v end
    end
    return nil
end

local function setHeadCondition(item, v)
    if not item or type(v) ~= "number" then return false end
    if item.setHeadCondition then
        local ok = safeCall(function() item:setHeadCondition(v) end)
        if ok then return true end
    end
    return false
end

-------------------------------------------------
-- ✅ 원본 스탯 저장 (1회)
-------------------------------------------------
local function ensureEnhanceBaseStats(item, md)
    if not item or not md then return end
    if md.RPGEnhanceBaseSaved then return end

    if item.getMinDamage then md.RPG_BaseMinDamage = item:getMinDamage() end
    if item.getMaxDamage then md.RPG_BaseMaxDamage = item:getMaxDamage() end
    if item.getConditionMax then md.RPG_BaseConditionMax = item:getConditionMax() end
    if item.getMaxRange then md.RPG_BaseMaxRange = item:getMaxRange() end
    if item.getWeaponLength then md.RPG_BaseWeaponLength = item:getWeaponLength() end
    if item.getMaxHitCount then md.RPG_BaseMaxHitCount = item:getMaxHitCount() end

    md.RPG_BaseSharpness = getSharpness(item)
    md.RPG_BaseHeadCondition = getHeadCondition(item)

    md.RPGEnhanceBaseSaved = true
end

-------------------------------------------------
-- ✅ 누적 보너스
-------------------------------------------------
local function computeCumulativeBonus(level)
    local mul = { dmg=1.0, dura=1.0, range=1.0, maxHit=0 }

    level = tonumber(level) or 0
    if level <= 0 then return mul end
    if level > 30 then level = 30 end

    for i = 1, level do
        local b = EnhanceTable[i]
        if b then
            if b.dmg   then mul.dmg   = mul.dmg * b.dmg end
            if b.dura  then mul.dura  = mul.dura * b.dura end
            if b.range then mul.range = mul.range * b.range end
            if b.maxHit then mul.maxHit = mul.maxHit + b.maxHit end
        end
    end
    return mul
end

local function applyEnhanceStats(item, level)
    if not item then return end
    local md = item:getModData()
    if not md then return end

    ensureEnhanceBaseStats(item, md)
    local bonus = computeCumulativeBonus(level)

    -- 공격력
    if md.RPG_BaseMinDamage and item.setMinDamage then
        safeCall(function() item:setMinDamage(md.RPG_BaseMinDamage * bonus.dmg) end)
    end
    if md.RPG_BaseMaxDamage and item.setMaxDamage then
        safeCall(function() item:setMaxDamage(md.RPG_BaseMaxDamage * bonus.dmg) end)
    end

    -- 내구도(ConditionMax) + Sharpness + HeadCondition
    if md.RPG_BaseConditionMax and item.setConditionMax then
        local newCondMax = math.floor(md.RPG_BaseConditionMax * bonus.dura + 0.5)
        if newCondMax < 1 then newCondMax = 1 end
        safeCall(function() item:setConditionMax(newCondMax) end)

        if item.getCondition and item.setCondition then
            safeCall(function()
                local curCond = item:getCondition()
                if type(curCond) == "number" and curCond > newCondMax then
                    item:setCondition(newCondMax)
                end
            end)
        end

        if md.RPG_BaseSharpness ~= nil then
            setSharpness(item, md.RPG_BaseSharpness * bonus.dura)
        end
        if md.RPG_BaseHeadCondition ~= nil then
            setHeadCondition(item, md.RPG_BaseHeadCondition * bonus.dura)
        end
    end

    -- 사거리 + WeaponLength
    if md.RPG_BaseMaxRange and item.setMaxRange then
        safeCall(function() item:setMaxRange(md.RPG_BaseMaxRange * bonus.range) end)
    end
    -- Physical weapon length affects melee contact, not firearm range.
    if not isSupportedFirearm(item) and md.RPG_BaseWeaponLength and item.setWeaponLength then
        safeCall(function() item:setWeaponLength(md.RPG_BaseWeaponLength * bonus.range) end)
    end

    -- 타격 최대수
    if md.RPG_BaseMaxHitCount and item.setMaxHitCount then
        safeCall(function()
            item:setMaxHitCount((md.RPG_BaseMaxHitCount or 1) + (bonus.maxHit or 0))
        end)
    end
end

-------------------------------------------------
-- ✅ 아이템 카운트 / 소모 + MP 싱크
-------------------------------------------------
local function countFullType(inv, fullType)
    if not inv or not fullType or fullType == "" then return 0 end
    local items = inv:getItems()
    if not items then return 0 end
    local c = 0
    for i=0, items:size()-1 do
        local it = items:get(i)
        if it and it.getFullType and it:getFullType() == fullType then
            c = c + 1
        end
    end
    return c
end

local function consumeFullType(inv, fullType, amount)
    if not inv or not fullType or fullType == "" then return false end
    amount = tonumber(amount) or 0
    if amount <= 0 then return true end

    if countFullType(inv, fullType) < amount then
        return false
    end

    for i=1, amount do
        local it = inv:FindAndReturn(fullType)
        if not it then return false end
        safeCall(function() inv:Remove(it) end)
        syncRemoveItem(inv, it)
    end

    return true
end

local function hasSacrifice(player)
    local inv = player and player:getInventory()
    if not inv then return false end
    return (countFullType(inv, SACRIFICE_ITEM_FULLTYPE) >= 1)
end

local function consumeSacrifice(player)
    local inv = player and player:getInventory()
    if not inv then return false end
    return consumeFullType(inv, SACRIFICE_ITEM_FULLTYPE, 1)
end

local function consumeOneSoul(inv)
    if not inv then return false end
    local it = inv:FindAndReturn(SOUL_ITEM_FULLTYPE)
    if not it then return false end
    inv:Remove(it)
    syncRemoveItem(inv, it)
    return true
end

-------------------------------------------------
-- ✅ 강화 확률 롤
-------------------------------------------------
local function rollEnhanceSuccess(targetLevel)
    targetLevel = tonumber(targetLevel) or 1
    if targetLevel < 1 then targetLevel = 1 end
    if targetLevel > 30 then targetLevel = 30 end

    local p = EnhanceChance[targetLevel]
    if type(p) ~= "number" then p = 1.0 end

    local r
    if ZombRandFloat then
        r = ZombRandFloat(0.0, 1.0)
    else
        r = (ZombRand(1000000) / 1000000)
    end

    return (r <= p), p, r
end

-------------------------------------------------
-- ✅ 강화 실행
-------------------------------------------------
local function doEnhance(player, item, mode)
    if not player or not item then return end
    if not isEnhanceableWeapon(item) then return end

    mode = tostring(mode or "normal")

    local md = item:getModData()
    md.RPGEnhanceLevel = tonumber(md.RPGEnhanceLevel) or 0
    if md.RPGEnhanceLevel < 0 then md.RPGEnhanceLevel = 0 end
    if md.RPGEnhanceLevel > 30 then md.RPGEnhanceLevel = 30 end

    local curLv = md.RPGEnhanceLevel
    local targetLv = curLv + 1

    if targetLv > 30 then
        sayToPlayer(player, tr(TXT.AlreadyMax, "Already max level."))
        sendEnhanceResult(player, item, false, curLv, curLv, targetLv, mode, "already_max")
        return
    end

    local inv = player:getInventory()
    if not inv then return end

    local needBlood = getRequiredBlood(targetLv)
    -- Validate both resources before any consumption: missing blood takes priority.
    if countFullType(inv, BLOOD_ITEM_FULLTYPE) < needBlood then
        sayToPlayer(player, tr(TXT.NotEnoughBlood, "Not enough Blood."))
        sendEnhanceResult(player, item, false, curLv, curLv, targetLv, mode, "not_enough_blood")
        return
    end
    if mode == "sacrifice" and not hasSacrifice(player) then
        sayToPlayer(player, tr(TXT.NoSacrifice, "No Sacrifice."))
        sendEnhanceResult(player, item, false, curLv, curLv, targetLv, mode, "no_sacrifice")
        return
    end
    if not consumeFullType(inv, BLOOD_ITEM_FULLTYPE, needBlood) then
        sayToPlayer(player, tr(TXT.NotEnoughBlood, "Not enough Blood."))
        sendEnhanceResult(player, item, false, curLv, curLv, targetLv, mode, "not_enough_blood")
        return
    end

    local preConsumedSacrifice = false
    if mode == "sacrifice" then
        if consumeSacrifice(player) then
            preConsumedSacrifice = true
        else
            sayToPlayer(player, tr(TXT.NoSacrifice, "No Sacrifice."))
            sendEnhanceResult(player, item, false, curLv, curLv, targetLv, mode, "no_sacrifice")
            return
        end
    end

    local success, p, r = rollEnhanceSuccess(targetLv)

    if success then
        md.RPGEnhanceLevel = targetLv
        applyNamePlus(item, targetLv)
        applyEnhanceStats(item, targetLv)
        syncWeaponToClients(player, item)

        local msg = (mode == "sacrifice")
            and fmtText(TXT.Success_Sacrifice, "Enhance Success (Sacrifice)! +%s", tostring(targetLv))
            or  fmtText(TXT.Success_Normal, "Enhance Success! +%s", tostring(targetLv))

        sayToPlayer(player, msg)

        if targetLv >= 20 and targetLv <= 30 then
            local bmsg = fmtText(TXT.BroadcastSuccess, "Someone succeeded in enhancing to +%s.", tostring(targetLv))
            sayToAllPlayers(bmsg, TXT.BroadcastSuccess, tostring(targetLv))
        end

        sendEnhanceResult(player, item, true, curLv, targetLv, targetLv, mode,
            preConsumedSacrifice and "success_sacrifice_consumed" or "success"
        )
    else
        if mode == "sacrifice" then
            md.RPGEnhanceLevel = curLv
            applyNamePlus(item, curLv)
            applyEnhanceStats(item, curLv)
            syncWeaponToClients(player, item)

            sayToPlayer(player, tr(TXT.Fail_Protected, "Enhance Failed. (Protected by Sacrifice)"))
            sendEnhanceResult(player, item, false, curLv, curLv, targetLv, mode, "fail_protected")
        else
            local newLv = curLv - 1
            if newLv < 0 then newLv = 0 end

            md.RPGEnhanceLevel = newLv
            applyNamePlus(item, newLv)
            applyEnhanceStats(item, newLv)
            syncWeaponToClients(player, item)

            sayToPlayer(player, tr(TXT.Fail_Down, "Enhance Failed. (-1)"))
            sendEnhanceResult(player, item, false, curLv, newLv, targetLv, mode, "fail_down")
        end
    end
end

-------------------------------------------------
-- ✅ 영혼 주입 실행
-------------------------------------------------
local function doSoulImbue(player, item)
    if not player or not item then return end
    if not isEnhanceableWeapon(item) then return end

    local inv = player:getInventory()
    if not inv then return end

    if not inv:FindAndReturn(SOUL_ITEM_FULLTYPE) then
        sayToPlayer(player, tr(TXT.Soul_NoSoul, "There is no soul to infuse."))
        return
    end

    -- Never recreate a loaded firearm for a repair. Recreating loses magazine,
    -- chambered rounds, ammunition, fire mode, weapon parts and item identity.
    -- Firearms (including RPG legendary revolver) repair in place; melee ritual is unchanged.
    if isSupportedFirearm(item) then
        local conditionMax = item.getConditionMax and item:getConditionMax() or nil
        if type(conditionMax) ~= "number" or conditionMax <= 0 or not item.setCondition then
            sayToPlayer(player, tr(TXT.Soul_Fail, "Soul infusion failed."))
            return
        end
        if not consumeOneSoul(inv) then
            sayToPlayer(player, tr(TXT.Soul_NoSoul, "There is no soul to infuse."))
            return
        end
        local repaired = safeCall(function() item:setCondition(conditionMax) end)
        if repaired then
            syncWeaponToClients(player, item)
            sayToPlayer(player, tr(TXT.Soul_Success, "The soul has been infused into the weapon."))
        else
            -- This method exists on B42 HandWeapon; guard unexpected API failures.
            -- Restore the consumed material in the rare failure path.
            local restored = inv:AddItem(SOUL_ITEM_FULLTYPE)
            if restored then syncAddItem(inv, restored) end
            sayToPlayer(player, tr(TXT.Soul_Fail, "Soul infusion failed."))
        end
        return
    end

    local md = item:getModData()
    local savedLv = tonumber(md and md.RPGEnhanceLevel) or 0
    if savedLv < 0 then savedLv = 0 end
    if savedLv > 30 then savedLv = 30 end

    local fullType = item:getFullType()
    local wasPrimary   = (player:getPrimaryHandItem() == item)
    local wasSecondary = (player:getSecondaryHandItem() == item)

    safeCall(function() inv:Remove(item) end)
    syncRemoveItem(inv, item)

    local newItem = inv:AddItem(fullType)
    if not newItem then
        sayToPlayer(player, tr(TXT.Soul_Fail, "Soul infusion failed."))
        return
    end
    -- Sync the newly repaired weapon only AFTER its saved enhancement stats are restored.
    local newMD = newItem:getModData()
    newMD.RPGEnhanceLevel = savedLv

    applyNamePlus(newItem, savedLv)
    applyEnhanceStats(newItem, savedLv)

    if newItem.getConditionMax and newItem.getCondition and newItem.setCondition then
        safeCall(function()
            local maxC = newItem:getConditionMax()
            if type(maxC) == "number" and maxC > 0 then
                newItem:setCondition(maxC)
            end
        end)
    end

    do
        local md2 = newItem:getModData()
        local bonus = computeCumulativeBonus(savedLv)

        if md2 and md2.RPG_BaseSharpness ~= nil then
            setSharpness(newItem, md2.RPG_BaseSharpness * (bonus.dura or 1.0))
        end
        if md2 and md2.RPG_BaseHeadCondition ~= nil then
            setHeadCondition(newItem, md2.RPG_BaseHeadCondition * (bonus.dura or 1.0))
        end
    end

    consumeOneSoul(inv)

    -- A pre-enhancement AddItem packet displayed the recreated weapon as +0 in MP.
    -- Send the fully configured item so the owner sees the saved enhancement immediately.
    syncAddItem(inv, newItem)

    if player.syncItemFields then safeCall(function() player:syncItemFields(newItem) end) end
    if player.syncItemModData then safeCall(function() player:syncItemModData(newItem) end) end
    if player.syncHandWeaponFields then safeCall(function() player:syncHandWeaponFields(newItem) end) end
    if newItem.transmitModData then safeCall(function() newItem:transmitModData() end) end

    if wasPrimary then safeCall(function() player:setPrimaryHandItem(newItem) end) end
    if wasSecondary then safeCall(function() player:setSecondaryHandItem(newItem) end) end

    if wasPrimary or wasSecondary then
        if player.syncHandWeaponFields then safeCall(function() player:syncHandWeaponFields(newItem) end) end
        if player.syncItemFields then safeCall(function() player:syncItemFields(newItem) end) end
        if player.syncItemModData then safeCall(function() player:syncItemModData(newItem) end) end
        if newItem.transmitModData then safeCall(function() newItem:transmitModData() end) end
    end

    -- Reuse the established owner enhancement-field snapshot on soul repair too.
    syncWeaponToClients(player, newItem)
    sayToPlayer(player, tr(TXT.Soul_Success, "The soul has been infused into the weapon."))
end

-------------------------------------------------
-- Exported handlers (called by server router)
-------------------------------------------------
function M.EnhanceWeapon(player, args)
    args = args or {}
    local itemId = args.itemId
    local mode   = args.mode or "normal"
    if not player or not itemId then return end

    local item = findItemByIdInInventory(player, itemId)
    if not item then return end
    doEnhance(player, item, mode)
end

function M.SoulImbueWeapon(player, args)
    args = args or {}
    local itemId = args.itemId
    if not player or not itemId then return end

    local item = findItemByIdInInventory(player, itemId)
    if not item then return end
    doSoulImbue(player, item)
end

return M
