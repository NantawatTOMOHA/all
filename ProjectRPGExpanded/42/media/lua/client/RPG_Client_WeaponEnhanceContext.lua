-------------------------------------------------
-- RPG_Client_WeaponEnhanceContext.lua (CLIENT)
-------------------------------------------------

require "ISUI/ISInventoryPaneContextMenu"
require "ISUI/ISToolTip"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISTickBox" -- ✅ 체크박스
require "ISUI/ISModalDialog" -- ✅ 가장 간단한 예/아니오 확인창

local MODULE = "RPGSkillTree"

-------------------------------------------------
-- ✅ 리밸런싱 강화 테이블(1~30)
-- ✅ 서버와 동일하게: 10/20/30에 maxHit=1 반영
-------------------------------------------------
local EnhanceTable = {
    [1]  = { dmg = 1.03 },
    [2]  = { dura = 1.03 },
    [3]  = { dmg = 1.03 },
    [4]  = { dura = 1.03 },
    [5]  = { range = 1.05 },

    [6]  = { dmg = 1.03 },
    [7]  = { dura = 1.03 },
    [8]  = { dmg = 1.03 },
    [9]  = { dura = 1.03 },
    [10] = { range = 1.10, maxHit = 1 },

    [11] = { dmg = 1.03 },
    [12] = { dura = 1.03 },
    [13] = { dmg = 1.03 },
    [14] = { dura = 1.03 },
    [15] = { range = 1.05 },

    [16] = { dmg = 1.03 },
    [17] = { dura = 1.03 },
    [18] = { dmg = 1.03 },
    [19] = { dura = 1.03 },
    [20] = { range = 1.10, maxHit = 1 },

    [21] = { dmg = 1.03 },
    [22] = { dura = 1.03 },
    [23] = { dmg = 1.03 },
    [24] = { dura = 1.03 },
    [25] = { range = 1.05 },

    [26] = { dmg = 1.03 },
    [27] = { dura = 1.03 },
    [28] = { dmg = 1.03 },
    [29] = { dura = 1.03 },
    [30] = { range = 1.15, maxHit = 1 },
}

-------------------------------------------------
-- ✅ 강화 성공 확률 테이블 (서버와 동일하게 유지)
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
-- ✅ (요청) 서버에서 쓰는 말풍선 키 이름으로 통일
-------------------------------------------------
local TXT = {
    NoSacrifice       = "UI_RPG_Enhance_NoSacrifice",
    AlreadyMax        = "UI_RPG_Enhance_AlreadyMax",
    NotEnoughBlood    = "UI_RPG_Enhance_NotEnoughBlood",

    Success_Normal    = "UI_RPG_Enhance_Success_Normal",
    Success_Sacrifice = "UI_RPG_Enhance_Success_Sacrifice",
    Fail_Down         = "UI_RPG_Enhance_Fail_Down",
    Fail_Protected    = "UI_RPG_Enhance_Fail_Protected",

    Soul_NoSoul       = "UI_RPG_Soul_NoSoul",
    Soul_Fail         = "UI_RPG_Soul_Fail",
    Soul_Success      = "UI_RPG_Soul_Success",

    BroadcastSuccess  = "UI_RPG_Enhance_BroadcastSuccess",
}

-------------------------------------------------
-- ✅ UI 표시용: 강화 필요 Evil Blood 개수 (서버와 동일)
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

-- Material icons match RPGSkillTreeItems.txt (base inventory item Icon values).
local BLOOD_FULLTYPE = 'RPGSkillTree.Evil_Blood'
local SACRIFICE_FULLTYPE = 'RPGSkillTree.Evil_Sacrifice'
local function countMaterial(player, fullType)
    local inv = player and player.getInventory and player:getInventory()
    local items = inv and inv.getItems and inv:getItems()
    if not items then return 0 end
    local count = 0
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if item and item.getFullType and item:getFullType() == fullType then
            count = count + 1
        end
    end
    return count
end

local function itemIconTexture(player, fullType, fallback)
    local inv = player and player.getInventory and player:getInventory()
    local items = inv and inv.getItems and inv:getItems()
    if items then
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item and item.getFullType and item:getFullType() == fullType and item.getTexture then
                local texture = item:getTexture()
                if texture then return texture end
            end
        end
    end
    if getTexture then
        return getTexture('Item_' .. fallback) or getTexture('media/ui/Item_' .. fallback .. '.png')
    end
    return nil
end

-------------------------------------------------
-- 근접무기 판별
-------------------------------------------------
local function isMeleeWeapon(item)
    if not item then return false end
    if not instanceof or not instanceof(item, "HandWeapon") then return false end
    if item.isRanged and item:isRanged() then return false end
    return true
end

-- Match the server-side eligibility test. Firearms must be Base or RPGSkillTree
-- HandWeapons with ranged combat and a defined ammunition type.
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
-- 여러 개 선택 시 첫 번째 근접무기
-------------------------------------------------
local function getFirstWeaponFromSelection(items)
    if not items then return nil end
    for _, v in ipairs(items) do
        local it = v
        if type(v) == "table" and v.items and v.items[1] then
            it = v.items[1]
        end
        if isEnhanceableWeapon(it) then
            return it
        end
    end
    return nil
end

-------------------------------------------------
-- 서버로 강화 요청
-------------------------------------------------
local function sendEnhance(player, item, mode)
    if not player or not item then return end
    if not item.getID then return end

    local args = { itemId = item:getID(), mode = mode or "normal" }
    if type(isMultiplayer) == "function" and not isMultiplayer() then
        if type(RPG_SP_DispatchCommand) == "function" then
            local panel = RPG_ItemInfoPanel and RPG_ItemInfoPanel.instance
            local md0 = item.getModData and item:getModData() or nil
            local prevLv = (panel and panel._pendingOldLv) or (tonumber(md0 and md0.RPGEnhanceLevel) or 0)
            RPG_SP_DispatchCommand(player, "EnhanceWeapon", args)
            if panel and panel.item == item and panel.fx and not panel.fx.queued then
                local md1 = item.getModData and item:getModData() or nil
                local newLv = tonumber(md1 and md1.RPGEnhanceLevel) or 0
                panel:receiveRitualResult({ itemId=item:getID(), success=newLv>prevLv,
                    oldLv=prevLv, newLv=newLv, targetLv=prevLv+1, mode=mode,
                    reason=(newLv>prevLv and "success") or (newLv<prevLv and "fail_down") or "fail_protected" })
            end
        end
    elseif sendClientCommand then
        sendClientCommand(player, MODULE, "EnhanceWeapon", args)
    end
end

-------------------------------------------------
-- 서버로 영혼 주입 요청
-------------------------------------------------
local function sendSoulImbue(player, item)
    if not player or not item then return end
    if not item.getID then return end

    local args = { itemId = item:getID() }
    if type(isMultiplayer) == "function" and not isMultiplayer() then
        if type(RPG_SP_DispatchCommand) == "function" then
            RPG_SP_DispatchCommand(player, "SoulImbueWeapon", args)
        end
    elseif sendClientCommand then
        sendClientCommand(player, MODULE, "SoulImbueWeapon", args)
    end
end

-------------------------------------------------
-- 번역 안전 헬퍼
-------------------------------------------------
local function T(key, fallback)
    local txt = getText(key)
    if not txt or txt == key then return fallback or key end
    return txt
end

-------------------------------------------------
-- 툴팁 부착 헬퍼
-------------------------------------------------
local function attachTooltip(option, titleKey, descKey)
    if not option then return end
    local tt = ISToolTip:new()
    tt:initialise()
    tt:setVisible(false)

    local title = T(titleKey, titleKey)
    local desc  = T(descKey, "")

    tt.description = "<RGB:1,1,1>" .. title .. " <LINE> <RGB:0.85,0.85,0.85>" .. desc
    option.toolTip = tt
end

-------------------------------------------------
-- ✅ 안전 호출/포맷 헬퍼
-------------------------------------------------
local function safeItemCall(item, methodName, ...)
    if not item then return nil end
    local fn = item[methodName]
    if type(fn) ~= "function" then return nil end
    local ok, ret = pcall(fn, item, ...)
    if not ok then return nil end
    if type(ret) ~= "number" then return nil end
    return ret
end

local function safeNumber(v)
    if type(v) ~= "number" then return nil end
    if v ~= v then return nil end
    return v
end

local function fmtNum(v, digits)
    v = safeNumber(v)
    if v == nil then return "-" end
    digits = digits or 2
    return string.format("%." .. tostring(digits) .. "f", v)
end

local function fmtInt(v)
    v = safeNumber(v)
    if v == nil then return "-" end
    return tostring(math.floor(v + 0.5))
end

local function percentDelta(base, cur)
    base = safeNumber(base)
    cur  = safeNumber(cur)
    if base == nil or cur == nil then return "" end
    if base == 0 then
        local d = cur - base
        if d == 0 then return "" end
        return string.format(" (%+s)", fmtNum(d, 2))
    end
    local p = (cur / base - 1.0) * 100.0
    if math.abs(p) < 0.005 then return "" end
    return string.format(" (%+0.1f%%)", p)
end

local function getSharpness(item)
    local v = safeItemCall(item, "getSharpness")
    if v ~= nil then return v end
    return safeItemCall(item, "getSharpnessMod")
end

local function getHeadCondition(item)
    return safeItemCall(item, "getHeadCondition")
end

local function getBaseFromModDataOrCurrent(item, mdKey, curMethodName)
    if not item then return nil end
    local md = item.getModData and item:getModData() or nil
    local base = md and md[mdKey] or nil
    if type(base) == "number" then return base end
    if curMethodName then return safeItemCall(item, curMethodName) end
    return nil
end

local function getCur(item, curMethodName)
    if not item or not curMethodName then return nil end
    return safeItemCall(item, curMethodName)
end

-------------------------------------------------
-- Next lines + success chance
-------------------------------------------------
local function getEnhanceLevel(item)
    local md = item and item.getModData and item:getModData() or nil
    local lv = (md and tonumber(md.RPGEnhanceLevel)) or 0
    if lv < 0 then lv = 0 end
    if lv > 30 then lv = 30 end
    return lv
end

local function getChanceForTargetLevel(targetLv)
    targetLv = tonumber(targetLv) or 1
    if targetLv < 1 then targetLv = 1 end
    if targetLv > 30 then targetLv = 30 end
    local p = EnhanceChance[targetLv]
    if type(p) ~= "number" then p = 1.0 end
    return p
end

local function buildNextBonusLines(item)
    if not item then return { "No item." } end

    local curLv = getEnhanceLevel(item)
    local nextLv = curLv + 1

    if nextLv > 30 then
        return { "Already max level (+30)." }
    end

    local p = getChanceForTargetLevel(nextLv)
    local chanceText = string.format("  (%0.1f%%)", p * 100.0)

    local b = EnhanceTable[nextLv] or {}
    local lines = {}

    table.insert(lines, string.format("Next: +%d%s", nextLv, chanceText))

    local any = false
    if b.dmg then
        any = true
        table.insert(lines, string.format("  - Damage %+0.1f%%", (b.dmg - 1.0) * 100.0))
    end
    if b.dura then
        any = true
        table.insert(lines, string.format("  - Durability %+0.1f%%", (b.dura - 1.0) * 100.0))
    end
    if b.range then
        any = true
        table.insert(lines, string.format("  - Range %+0.1f%%", (b.range - 1.0) * 100.0))
    end
    if b.maxHit then
        any = true
        table.insert(lines, string.format("  - Max Hit %+d", tonumber(b.maxHit) or 0))
    end

    if not any then
        table.insert(lines, "  - (No bonus data)")
    end
    local mdF = item.getModData and item:getModData() or nil   -- Survivor PDA 1.0.12: the forge level stays on top
    local fl = math.max(0, math.floor(tonumber(mdF and mdF.PRPGEForge) or 0))
    if fl > 0 then table.insert(lines, "  "..string.gsub(T("UI_PRPGE_FG_info_kept","The forge level [L] stays on top of this"), "%[L%]", "+"..fl)) end

    return lines
end

-------------------------------------------------
-- ✅ Item Info Panel
-------------------------------------------------
RPG_ItemInfoPanel = ISPanel:derive("RPG_ItemInfoPanel")
RPG_ItemInfoPanel.instance = nil

function RPG_ItemInfoPanel:new(x, y, w, h, player, item, mode, showButtons)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self

    o.player = player
    o.item = item
    o.mode = mode or "normal"
    o.showButtons = (showButtons == true)
    o.backgroundColor = {r=0, g=0, b=0, a=0.85}
    o.borderColor = {r=1, g=1, b=1, a=0.4}
    o.moveWithMouse = true

    o.lastResult = nil
    o.useSacrifice = (o.mode == "sacrifice")
    -- Visual-only enhancement ritual; success is decided exclusively by the server.
    o.fx = { phase="idle", started=0, queued=nil, revealed=0, fallbackFrames=0 }
    o._fxPrevMs = 0

    return o
end

function RPG_ItemInfoPanel:initialise()
    ISPanel.initialise(self)
end

-- The game's monotonic UI clock is preferred; frame fallback is only for test environments.
local function enhanceNow(panel)
    if getTimestampMs then
        local ok, v = pcall(getTimestampMs)
        if ok and type(v) == "number" and v > 0 then return v end
    end
    panel.fx.fallbackFrames = (panel.fx.fallbackFrames or 0) + 1
    return panel.fx.fallbackFrames * 16
end

local function enhanceUISound(name)
    return require('RPG_Client_ModAudio').play(name)
end

function RPG_ItemInfoPanel:beginRitual()
    local fx = self.fx
    if fx.phase == "waiting" or fx.phase == "charging" then return false end
    fx.phase = "charging"
    fx.started = enhanceNow(self)
    fx.queued = nil
    fx.revealed = 0
    fx.ticks = 0
    self.lastResult = nil
    if self.confirmBtn then self.confirmBtn.enable = false end
    if self.sacrificeTick then self.sacrificeTick.enable = false end
    enhanceUISound("RPG_EnhanceStart")
    return true
end

function RPG_ItemInfoPanel:receiveRitualResult(result)
    if not result then return end
    -- Only the result from the player's current item may reveal this window.
    local wantId = self.item and self.item.getID and self.item:getID() or nil
    if wantId and result.itemId and wantId ~= result.itemId then return end
    local fx = self.fx
    if fx.phase ~= "charging" and fx.phase ~= "waiting" then return end
    if fx.queued then return end  -- duplicate network packet
    if result.reason == 'not_enough_blood' or result.reason == 'no_sacrifice'
        or result.reason == 'already_max' then
        -- Inventory changed during network transit: immediately abort the ritual.
        fx.phase = 'idle'
        fx.queued = nil
        self.lastResult = result
        if self.confirmBtn then self.confirmBtn.enable = true end
        if self.sacrificeTick then self.sacrificeTick.enable = true end
        self:refreshAll()
        return
    end
    fx.queued = result
end

function RPG_ItemInfoPanel:finishRitual(now)
    local fx = self.fx
    local result = fx.queued
    if not result then return end
    self.lastResult = result
    fx.queued = nil
    fx.phase = "result"
    fx.revealed = now or enhanceNow(self)
    if self.confirmBtn then self.confirmBtn.enable = true end
    if self.sacrificeTick then self.sacrificeTick.enable = true end
    if result.success then
        enhanceUISound((tonumber(result.newLv) or 0) >= 20 and "RPG_EnhanceLegendary" or "RPG_EnhanceRare")
    elseif result.reason ~= "not_enough_blood" and result.reason ~= "already_max" and result.reason ~= "no_sacrifice" then
        enhanceUISound("RPG_EnhanceCommon")
    end
    self:refreshAll()
end

function RPG_ItemInfoPanel:tickRitual()
    local fx = self.fx
    local now = enhanceNow(self)
    if fx.phase == "charging" then
        -- A rising three-beat sound cue builds anticipation, never changes odds.
        local elapsed = math.max(0, now - fx.started)
        local beat = (elapsed >= 1350 and 3) or (elapsed >= 930 and 2)
            or (elapsed >= 500 and 1) or 0
        if beat > (fx.ticks or 0) then
            fx.ticks = beat
            enhanceUISound("RPG_EnhanceTick")
        end
        if fx.queued and now - fx.started >= 1750 then
            self:finishRitual(now)
        end
    elseif fx.phase == "result" and now - fx.revealed > 2250 then
        fx.phase = "idle"
    end
    return now
end

function RPG_ItemInfoPanel:updateChanceLabel()
    if not self.chanceLabel then return end

    if not self.item then
        self.chanceLabel:setName(T("UI_RPG_EnhanceSuccessChance", "Enhance Success Chance") .. ": -")
        return
    end

    local curLv = getEnhanceLevel(self.item)
    local nextLv = curLv + 1
    if nextLv > 30 then
        self.chanceLabel:setName(T("UI_RPG_EnhanceSuccessChance", "Enhance Success Chance") .. ": -")
        return
    end

    local p = getChanceForTargetLevel(nextLv)
    local txt = string.format("%s: %0.1f%%", T("UI_RPG_EnhanceSuccessChance", "Enhance Success Chance"), p * 100.0)
    self.chanceLabel:setName(txt)
end

-------------------------------------------------
-- ✅ 필요재료 라벨 갱신: 번역키는 사용자가 준 키로 고정
--    UI_RPG_EnhanceRequiredMaterial
-------------------------------------------------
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
local function missingMaterialText(materialName, required, have)
    return fmtText('UI_RPG_Enhance_MaterialShortage',
        'Not enough materials: %s (need %s / have %s)',
        materialName, tostring(required), tostring(have))
end

function RPG_ItemInfoPanel:updateMaterialsLabel()
    if not self.materialsLabel then return end
    local haveBlood = countMaterial(self.player, BLOOD_FULLTYPE)
    local haveSacrifice = countMaterial(self.player, SACRIFICE_FULLTYPE)
    local curLv = self.item and getEnhanceLevel(self.item) or 30
    local nextLv = curLv + 1
    self._lastBlood = haveBlood
    self._lastSacrifice = haveSacrifice
    self._lastMaterialLevel = curLv

    if nextLv > 30 then
        self.materialsLabel:setName(T('UI_RPG_EnhanceRequiredMaterial', 'Required Material') .. ': -')
    else
        local required = getRequiredBlood(nextLv)
        self.materialsLabel:setName(fmtText('UI_RPG_Enhance_BloodRequired',
            '%s: %s x%s (%s remaining)',
            T('UI_RPG_EnhanceRequiredMaterial', 'Required Material'),
            T('UI_RPG_Material_EvilBlood', 'Evil Blood'),
            tostring(required), tostring(haveBlood)))
    end
    self.materialsLabel.r = (nextLv <= 30 and haveBlood < getRequiredBlood(nextLv)) and 1 or 0.95
    self.materialsLabel.g = (nextLv <= 30 and haveBlood < getRequiredBlood(nextLv)) and 0.50 or 0.95
    self.materialsLabel.b = (nextLv <= 30 and haveBlood < getRequiredBlood(nextLv)) and 0.50 or 0.95

    if self.sacrificeCountLabel then
        self.sacrificeCountLabel:setName(fmtText('UI_RPG_Enhance_Remaining',
            '(%s remaining)', tostring(haveSacrifice)))
        self.sacrificeCountLabel.r = (haveSacrifice == 0) and 1 or 0.90
        self.sacrificeCountLabel.g = (haveSacrifice == 0) and 0.50 or 0.90
        self.sacrificeCountLabel.b = (haveSacrifice == 0) and 0.50 or 0.90
    end
    -- Prefer actual item texture; fallback to the script-defined icon for zero stock.
    self.bloodMaterialTexture = itemIconTexture(self.player, BLOOD_FULLTYPE, 'Paint_Red')
    self.sacrificeMaterialTexture = itemIconTexture(self.player, SACRIFICE_FULLTYPE, 'Wallpaper_BeigeStripe')
end

function RPG_ItemInfoPanel:update()
    if ISPanel.update then ISPanel.update(self) end
    if self.showButtons and self.materialsLabel then
        local blood = countMaterial(self.player, BLOOD_FULLTYPE)
        local sacrifice = countMaterial(self.player, SACRIFICE_FULLTYPE)
        local level = self.item and getEnhanceLevel(self.item) or 30
        if blood ~= self._lastBlood or sacrifice ~= self._lastSacrifice
            or level ~= self._lastMaterialLevel then
            self:updateMaterialsLabel()
        end
    end
end

function RPG_ItemInfoPanel:updateResultText()
    if not self.resultLabel then return end
    if not self.lastResult then
        self.resultLabel:setName("")
        return
    end

    local r = self.lastResult
    local oldLv = tonumber(r.oldLv) or 0
    local newLv = tonumber(r.newLv) or 0

    if r.reason == 'not_enough_blood' then
        self.resultLabel:setName(missingMaterialText(
            T('UI_RPG_Material_EvilBlood', 'Evil Blood'),
            getRequiredBlood(tonumber(r.targetLv) or (getEnhanceLevel(self.item) + 1)),
            countMaterial(self.player, BLOOD_FULLTYPE)))
        self.resultLabel.r, self.resultLabel.g, self.resultLabel.b = 1, 0.42, 0.42
        return
    elseif r.reason == 'no_sacrifice' then
        self.resultLabel:setName(missingMaterialText(
            T('UI_RPG_Material_EvilSacrifice', 'Evil Sacrifice'),
            1, countMaterial(self.player, SACRIFICE_FULLTYPE)))
        self.resultLabel.r, self.resultLabel.g, self.resultLabel.b = 1, 0.42, 0.42
        return
    elseif r.reason == 'already_max' then
        self.resultLabel:setName(T('UI_RPG_Enhance_AlreadyMax', 'Already max level.'))
        return
    end
    self.resultLabel.r, self.resultLabel.g, self.resultLabel.b = 1, 1, 1
    if r.success then
        local base = T("UI_RPG_EnhanceResult_Success", "Blood has been imbued into the item.")
        local lvTxt = string.format("  (+%d -> +%d)", oldLv, newLv)
        self.resultLabel:setName(base .. " " .. lvTxt)
    else
        local base = T("UI_RPG_EnhanceResult_Fail", "The item rejects the blood.")
        local lvTxt = string.format("  (+%d -> +%d)", oldLv, newLv)
        self.resultLabel:setName(base .. " " .. lvTxt)
    end
end

function RPG_ItemInfoPanel:onToggleSacrifice()
    if self.fx and self.fx.phase == "charging" then return end
    if not self.sacrificeTick then return end
    self.useSacrifice = (self.sacrificeTick.selected[1] == true)
end

function RPG_ItemInfoPanel:createChildren()
    ISPanel.createChildren(self)

    local pad = 22
    local y = 18

    local name = (self.item and self.item.getName and self.item:getName()) or "Item Info"
    self.titleLabel = ISLabel:new(pad, y, 24, name, 1, 1, 1, 1, UIFont.Large, true)
    self:addChild(self.titleLabel)

    local closeW, closeH = 80, 24
    self.closeBtn = ISButton:new(self.width - closeW - pad, y, closeW, closeH, T("UI_Close", "Close"), self, RPG_ItemInfoPanel.onClose)
    self.closeBtn:initialise()
    self:addChild(self.closeBtn)

    y = y + 46

    self.iconX = pad + 12
    self.iconY = y + 7
    self.iconSize = 86

    y = y + self.iconSize + 34

    self.previewY = y
    self:buildPreview()
    y = self.previewYEnd + 18

    self.headerStat = ISLabel:new(pad, y, 18, T("UI_RPG_Stat", "Stat"), 1, 1, 1, 1, UIFont.Medium, true)
    self:addChild(self.headerStat)

    self.headerBase = ISLabel:new(pad + 260, y, 18, T("UI_RPG_Base", "Base"), 1, 1, 1, 1, UIFont.Medium, true)
    self:addChild(self.headerBase)

    self.headerEnh = ISLabel:new(pad + 410, y, 18, T("UI_RPG_Enhanced", "Enhanced"), 1, 1, 1, 1, UIFont.Medium, true)
    self:addChild(self.headerEnh)

    y = y + 24
    self.rowsY = y
    self:buildRows()

    if self.showButtons then
        local btnY = self.height - 34 - pad

        local lineH = 18
        local cbH   = 18
        local descH = 18

        local descY  = btnY - lineH - 2
        local cbY    = descY - descH - 2
        local warnY  = cbY   - cbH   - 2
        local chanceY= warnY - lineH - 2

        -- ✅ 필요재료(번역키 UI_RPG_EnhanceRequiredMaterial) 는 chance 위에
        local matY   = chanceY - lineH - 2
        local resultY= matY   - lineH - 2

        self.resultLabel = ISLabel:new(pad, resultY, 18, "", 1, 1, 1, 1, UIFont.Small, true)
        self:addChild(self.resultLabel)
        self:updateResultText()

        self.bloodMaterialX, self.bloodMaterialY = pad, matY
        self.materialsLabel = ISLabel:new(pad + 24, matY, 18, "", 0.95, 0.95, 0.95, 1, UIFont.Small, true)
        self:addChild(self.materialsLabel)
        self:updateMaterialsLabel()

        self.chanceLabel = ISLabel:new(pad, chanceY, 18, "", 1, 1, 1, 1, UIFont.Small, true)
        self:addChild(self.chanceLabel)
        self:updateChanceLabel()

        self.warningLabel = ISLabel:new(pad, warnY, 18, T("UI_RPG_EnhanceFailDown", "On failure, enhance level decreases."), 1, 0.6, 0.6, 1, UIFont.Small, true)
        self:addChild(self.warningLabel)

        self.sacrificeTick = ISTickBox:new(pad, cbY, 200, cbH, "", self, RPG_ItemInfoPanel.onToggleSacrifice)
        self.sacrificeTick:initialise()
        self.sacrificeTick:addOption(T("UI_RPG_SacrificeEnhance", "Offer Sacrifice"), nil)
        self.sacrificeTick.selected[1] = (self.useSacrifice == true)
        self:addChild(self.sacrificeTick)

        self.sacrificeMaterialX, self.sacrificeMaterialY = pad + 205, cbY
        self.sacrificeCountLabel = ISLabel:new(pad + 229, cbY, 18, "", 0.90, 0.90, 0.90, 1, UIFont.Small, true)
        self:addChild(self.sacrificeCountLabel)
        self:updateMaterialsLabel()

        self.sacrificeDesc = ISLabel:new(
            pad + 22, descY, 18,
            T("UI_RPG_SacrificeEnhanceDesc", "Protects enhancement level from dropping on failure. Consumes a sacrifice."),
            0.85, 0.85, 0.85, 1, UIFont.Small, true
        )
        self:addChild(self.sacrificeDesc)

        self.confirmBtn = ISButton:new(pad, btnY, 286, 32, T("UI_RPG_BloodImbuement", "Blood Imbuement"), self, RPG_ItemInfoPanel.onConfirm)
        self.confirmBtn:initialise()
        self:addChild(self.confirmBtn)

        self.cancelBtn = ISButton:new(self.width - pad - 138, btnY, 138, 32, T("UI_RPG_Cancle", "Cancel"), self, RPG_ItemInfoPanel.onClose)
        self.cancelBtn:initialise()
        self:addChild(self.cancelBtn)
    end
end

function RPG_ItemInfoPanel:buildPreview()
    self._previewDyn = self._previewDyn or {}
    for _, c in ipairs(self._previewDyn) do
        if c and c.parent then self:removeChild(c) end
    end
    self._previewDyn = {}

    local pad = 26
    local y = self.previewY

    local lines = buildNextBonusLines(self.item)
    for i=1, #lines do
        local lab = ISLabel:new(pad, y, 18, lines[i], 0.9, 0.9, 0.9, 1, UIFont.Small, true)
        self:addChild(lab)
        table.insert(self._previewDyn, lab)
        y = y + 16
    end

    self.previewYEnd = y
end

function RPG_ItemInfoPanel:buildRows()
    local pad = 26
    local y = self.rowsY

    self._dyn = self._dyn or {}
    for _, c in ipairs(self._dyn) do
        if c and c.parent then self:removeChild(c) end
    end
    self._dyn = {}

    local item = self.item
    if not item then return end
    local md = item.getModData and item:getModData() or {}

    local function addRow(label, baseVal, curVal, isInt)
        local l = ISLabel:new(pad, y, 18, label, 0.9, 0.9, 0.9, 1, UIFont.Small, true)
        self:addChild(l); table.insert(self._dyn, l)

        local baseText = isInt and fmtInt(baseVal) or fmtNum(baseVal, 2)
        local curText  = isInt and fmtInt(curVal)  or fmtNum(curVal, 2)

        local b = ISLabel:new(pad + 260, y, 18, baseText, 0.85, 0.85, 0.85, 1, UIFont.Small, true)
        self:addChild(b); table.insert(self._dyn, b)

        local d = percentDelta(baseVal, curVal)
        local e = ISLabel:new(pad + 410, y, 18, curText .. d, 1, 1, 1, 1, UIFont.Small, true)
        self:addChild(e); table.insert(self._dyn, e)

        y = y + 18
    end

    local baseMin = getBaseFromModDataOrCurrent(item, "RPG_BaseMinDamage", "getMinDamage")
    local curMin  = getCur(item, "getMinDamage")

    local baseMax = getBaseFromModDataOrCurrent(item, "RPG_BaseMaxDamage", "getMaxDamage")
    local curMax  = getCur(item, "getMaxDamage")

    local baseCondMax = getBaseFromModDataOrCurrent(item, "RPG_BaseConditionMax", "getConditionMax")
    local curCondMax  = getCur(item, "getConditionMax")

    local baseCrit = getBaseFromModDataOrCurrent(item, "RPG_BaseCritChance", "getCriticalChance")
    local curCrit  = getCur(item, "getCriticalChance")

    local baseRange = getBaseFromModDataOrCurrent(item, "RPG_BaseMaxRange", "getMaxRange")
    local curRange  = getCur(item, "getMaxRange")

    local baseHit = getBaseFromModDataOrCurrent(item, "RPG_BaseMaxHitCount", "getMaxHitCount")
    local curHit  = getCur(item, "getMaxHitCount")

    local baseSharp = (md and type(md.RPG_BaseSharpness) == "number") and md.RPG_BaseSharpness or getSharpness(item)
    local curSharp  = getSharpness(item)

    local baseHead = (md and type(md.RPG_BaseHeadCondition) == "number") and md.RPG_BaseHeadCondition or getHeadCondition(item)
    local curHead  = getHeadCondition(item)

    local lv = (md and md.RPGEnhanceLevel) or 0
    addRow("Enhance Level", lv, lv, true)
    do   -- Survivor PDA 1.0.12: the forge level is part of the current stats (its own row)
        local fl=math.max(0,math.floor(tonumber(md and md.PRPGEForge) or 0))
        if fl>0 then local FDf=PRPGE_ForgeData;local c=FDf and FDf.Color and FDf.Color(fl) or {1,.8,.3}
            local l=ISLabel:new(pad, y, 18, T("UI_PRPGE_FG_info_forge","Forge Level"), c[1], c[2], c[3], 1, UIFont.Small, true);self:addChild(l);table.insert(self._dyn, l)
            local e=ISLabel:new(pad + 410, y, 18, "+"..fl, c[1], c[2], c[3], 1, UIFont.Small, true);self:addChild(e);table.insert(self._dyn, e)
            y = y + 18 end
    end

    addRow("Min Damage", baseMin, curMin, false)
    addRow("Max Damage", baseMax, curMax, false)
    addRow("Condition Max", baseCondMax, curCondMax, true)
    addRow("Critical Chance", baseCrit, curCrit, false)
    addRow("Max Range", baseRange, curRange, false)
    addRow("Max Hit Count", baseHit, curHit, true)

    if baseSharp ~= nil or curSharp ~= nil then
        addRow("Sharpness", baseSharp, curSharp, false)
    end
    if baseHead ~= nil or curHead ~= nil then
        addRow("Head Condition", baseHead, curHead, false)
    end
end

function RPG_ItemInfoPanel:refreshAll()
    self:buildPreview()
    self:buildRows()
    self:updateMaterialsLabel()
    self:updateChanceLabel()
    self:updateResultText()
end

function RPG_ItemInfoPanel:onConfirm()
    if not self.player or not self.item then return end
    if self.fx and (self.fx.phase == 'charging' or self.fx.phase == 'waiting') then return end
    local nextLv = getEnhanceLevel(self.item) + 1
    local reason = nil
    if nextLv > 30 then
        reason = 'already_max'
    elseif countMaterial(self.player, BLOOD_FULLTYPE) < getRequiredBlood(nextLv) then
        reason = 'not_enough_blood'
    elseif self.useSacrifice and countMaterial(self.player, SACRIFICE_FULLTYPE) < 1 then
        reason = 'no_sacrifice'
    end
    if reason then
        -- No client command, no sound, and no animation for missing materials.
        self.fx.phase = 'idle'
        self.fx.queued = nil
        self.lastResult = { reason = reason, targetLv = nextLv }
        self:updateMaterialsLabel()
        self:updateResultText()
        return
    end
    if not self:beginRitual() then return end
    self._pendingOldLv = getEnhanceLevel(self.item)
    self:updateResultText()
    local mode = (self.useSacrifice == true) and "sacrifice" or "normal"
    sendEnhance(self.player, self.item, mode)
end

function RPG_ItemInfoPanel:onClose()
    self:setVisible(false)
    self:removeFromUIManager()
end

function RPG_ItemInfoPanel:prerender()
    ISPanel.prerender(self)
    local w, h = self.width, self.height
    local item = self.item
    local pad = 18
    local lvl = getEnhanceLevel(item)
    local target = math.min(30, lvl + 1)
    local p = (lvl >= 30) and 1 or getChanceForTargetLevel(target)
    -- Three-layer forge frame: dark iron, illuminated trim, and tier-tinted accents.
    self:drawRect(2, 2, w-4, 48, 0.92, 0.055, 0.095, 0.14)
    self:drawRect(2, 49, w-4, 3, 0.9, 0.11, 0.66, 0.73)
    self:drawRectBorder(1, 1, w-2, h-2, 0.85, 0.24, 0.54, 0.59)
    self:drawRect(pad, 61, w-pad*2, 125, 0.78, 0.055, 0.10, 0.15)
    self:drawRectBorder(pad, 61, w-pad*2, 125, 0.66, 0.26, 0.49, 0.53)
    self:drawRect(pad+8, 67, 106, 107, 0.70, 0.02, 0.035, 0.07)
    self:drawRectBorder(pad+8, 67, 106, 107, 0.85, 0.36, 0.77, 0.82)

    -- Progress and success chance belong to the visual preview; never simulate a roll.
    local x = pad+134
    self:drawText("PROJECT RPG  /  +" .. tostring(lvl) .. "  >  +" .. tostring(target), x, 76,
        0.78, 0.91, 0.94, 1, UIFont.Medium)
    self:drawText(T("UI_RPG_EnhanceSuccessChance", "Success Chance") .. ": " .. string.format("%.1f%%", p*100),
        x, 111, 0.78, 0.83, 0.87, 1, UIFont.Small)
    local barW = w - x - pad - 15
    self:drawRect(x, 142, barW, 12, 0.80, 0.04, 0.07, 0.10)
    self:drawRect(x, 142, math.max(2,barW*p), 12, 0.96, 0.12, 0.78, 0.75)
    self:drawRectBorder(x, 142, barW, 12, 0.70, 0.31, 0.62, 0.65)
    local rowsHeight = self.rowsY and (self.rowsY + 10*18 + 12) or 470
    if self.rowsY then
        self:drawRect(pad, self.rowsY-30, w-pad*2, rowsHeight - self.rowsY + 34,
            0.50, 0.06, 0.08, 0.12)
        for i=0,9 do
            if i % 2 == 0 then
                self:drawRect(pad+3, self.rowsY+i*18-1, w-pad*2-6, 18, 0.18, 0.25, 0.35, 0.43)
            end
        end
    end
    -- Large readable item art, no new assets / texture dependencies.
    if item and item.getTexture then
        local tex = item:getTexture()
        if tex then
            self:drawTextureScaledAspect(tex, self.iconX, self.iconY, self.iconSize, self.iconSize,
                1, 1, 1, 1)
        end
    end
    if self.showButtons then
        if self.bloodMaterialTexture and self.bloodMaterialX then
            self:drawTextureScaledAspect(self.bloodMaterialTexture,
                self.bloodMaterialX, self.bloodMaterialY, 18, 18, 1, 1, 1, 1)
        end
        if self.sacrificeMaterialTexture and self.sacrificeMaterialX then
            self:drawTextureScaledAspect(self.sacrificeMaterialTexture,
                self.sacrificeMaterialX, self.sacrificeMaterialY, 18, 18, 1, 1, 1, 1)
        end
    end
end

function RPG_ItemInfoPanel:render()
    ISPanel.render(self)
    local fx = self.fx
    if not fx then return end
    local now = self:tickRitual()
    local phase = fx.phase
    if phase ~= "charging" and phase ~= "result" then return end
    local w = self.width
    local x, y, bw, bh = 26, 193, w-52, 298
    local elapsed = ((phase == "result") and (now - fx.revealed) or (now - fx.started))
    if elapsed < 0 then elapsed=0 end
    local charging = (phase == "charging")
    local progress = math.min(1, elapsed / 1750)
    if charging and not fx.queued then progress=math.min(progress, 0.88) end
    local success = fx.queued and fx.queued.success or (self.lastResult and self.lastResult.success)
    local red, green, blue = 0.17,0.80,0.94
    if not charging then
        if success then
            if (tonumber(self.lastResult and self.lastResult.newLv) or 0) >= 20 then
                red,green,blue = 1.0,0.75,0.24 -- legendary high-level gold
            else
                red,green,blue = 0.22,0.95,0.56
            end
        elseif self.lastResult and self.lastResult.reason == "fail_protected" then
            red,green,blue = 1.0,0.70,0.22
        else red,green,blue = 0.96,0.26,0.31 end
    end
    local pulse = (math.sin(elapsed*0.011) + 1)*0.5
    self:drawRect(x, y, bw, bh, 0.96, 0.018,0.035,0.075)
    self:drawRectBorder(x, y, bw, bh, 0.95, red,green,blue)
    self:drawRect(x+9, y+9, bw-18, 4, 0.75,red,green,blue)
    local cx, cy = w/2, y + 139
    -- Pulsing square runes and inward-moving particles give a ritual feel without assets.
    for i=0,4 do
        local radius = 42 + i*16 + pulse*4
        local a = (0.32 + 0.27*pulse) * (1-i*0.11)
        self:drawRectBorder(cx-radius,cy-radius,radius*2,radius*2,a,red,green,blue)
    end
    local angle = elapsed * 0.004
    for j=1,12 do
        local theta = j * 0.5235987756 + angle * ((j%2==0) and 1 or -1)
        local radius = 72 + (j%4)*19 - (charging and progress*14 or 0)
        local px = cx + math.cos(theta)*radius
        local py = cy + math.sin(theta)*radius
        local sz = (j%3)+2
        self:drawRect(px,py,sz,sz,0.45+0.4*pulse,red,green,blue)
    end
    if charging then
        local waiting = fx.queued == nil and elapsed > 1750
        local label = waiting and T("UI_RPG_Reveal_ServerDelay", "Waiting for server...")
                or T("UI_RPG_EnhanceTrying", "Enhancing...")
        self:drawTextCentre(label, cx, y+244, 0.82,0.91,0.96,1,UIFont.Medium)
        self:drawRect(x+35,y+271,bw-70,10,0.8,0.04,0.06,0.12)
        self:drawRect(x+35,y+271,(bw-70)*progress,10,0.9,red,green,blue)
    else
        local result = self.lastResult or {}
        local label
        if result.success then
            label = T("UI_RPG_EnhanceResult_Success", "Enhancement successful!")
        elseif result.reason == "fail_protected" then
            label = T("UI_RPG_Enhance_Fail_Protected", "Enhancement failed - protected")
        elseif result.reason == "not_enough_blood" then
            label = T("UI_RPG_Enhance_NotEnoughBlood", "Not enough blood")
        elseif result.reason == "no_sacrifice" then
            label = T("UI_RPG_Enhance_NoSacrifice", "No sacrifice")
        elseif result.reason == "already_max" then
            label = T("UI_RPG_Enhance_AlreadyMax", "Already max level")
        else
            label = T("UI_RPG_EnhanceResult_Fail", "Enhancement failed!")
        end
        self:drawTextCentre(label, cx, y+232, red,green,blue,1,UIFont.Medium)
        self:drawTextCentre(string.format("+%d   >   +%d", tonumber(result.oldLv) or 0,
            tonumber(result.newLv) or 0),cx,y+262,0.9,0.95,0.98,1,UIFont.Large)
        local flash = math.max(0,1-elapsed/420)
        if flash>0 then self:drawRect(x+1,y+1,bw-2,bh-2,0.42*flash,red,green,blue) end
    end
end

local function openItemInfo(player, item, mode, showButtons)
    if not player or not item then return end

    if RPG_ItemInfoPanel.instance and RPG_ItemInfoPanel.instance:getIsVisible() then
        RPG_ItemInfoPanel.instance:onClose()
    end

    local w, h = 650, 700
    local x = (getCore():getScreenWidth()  - w) / 2
    local y = (getCore():getScreenHeight() - h) / 2

    local ui = RPG_ItemInfoPanel:new(x, y, w, h, player, item, mode, showButtons)
    ui:initialise()
    ui:addToUIManager()
    ui:setVisible(true)

    RPG_ItemInfoPanel.instance = ui
end

-------------------------------------------------
-- 컨텍스트 메뉴
-------------------------------------------------
local function OnFillInventoryObjectContextMenu(playerIndex, context, items)
    if not require('PRPGE_Settings').Get('SkillTreeEnabled') then return end   -- Survivor PDA 1.0.4: not while the skill tree is off
    local player = getSpecificPlayer(playerIndex) or getPlayer()
    if not player or not context or not items then return end

    local weapon = getFirstWeaponFromSelection(items)
    if not weapon then return end

    -- Survivor PDA 1.0.12 (user): Weapon Blood Imbuement, Soul Imbuement and their Item Info window are gone -
    -- only the forge (Bank > FORGE) upgrades weapons; the weapon's tooltip shows its forge level and bonuses
    if true then return end
end

Events.OnFillInventoryObjectContextMenu.Add(OnFillInventoryObjectContextMenu)

-------------------------------------------------
-- 서버 -> 클라 메시지 수신
-------------------------------------------------
local function OnServerCommand(module, command, args)
    if module ~= MODULE then return end
    args = args or {}

    if command == "EnhanceSay" then
        local player = getPlayer()
        local text = args.text and require('PRPGE_SayText').T(tostring(args.text))   -- v0.10.100
        -- 1.0.3: the "+N" broadcast carries its key and number (a server in another language sends its own text)
        if args.textKey == 'UI_RPG_Enhance_BroadcastSuccess' and args.textArg ~= nil and type(getText) == 'function' then
            local ok, translated = pcall(getText, args.textKey, tostring(args.textArg))
            if ok and type(translated) == 'string' and translated ~= '' and translated ~= args.textKey then text = translated end
        end
        if player and player.Say and text then
            player:Say(text)
        end
        return
    end

    if command == "EnhanceItemSnapshot" then
        -- Update ONLY the owner's matching inventory instance. Do not drop/re-add,
        -- replace item IDs, re-equip, or touch firearm chamber/magazine/attachments.
        local player = getPlayer and getPlayer() or nil
        local inv = player and player.getInventory and player:getInventory() or nil
        local items = inv and inv.getItems and inv:getItems() or nil
        if not items then return end
        local id = tonumber(args.itemId)
        if not id or type(args.fullType) ~= "string" then return end

        local item
        for i = 0, items:size() - 1 do
            local candidate = items:get(i)
            if candidate and candidate.getID and candidate.getFullType
                and candidate:getID() == id and candidate:getFullType() == args.fullType then
                item = candidate
                break
            end
        end
        if not item or (instanceof and not instanceof(item, "HandWeapon")) then return end
        local md = item.getModData and item:getModData() or nil
        local level = tonumber(args.level)
        if not md or not level or level < 0 or level > 30 or level ~= math.floor(level) then return end

        local function setNumber(method, value)
            if type(value) ~= "number" or value ~= value
                or value <= -1000000000 or value >= 1000000000 then return end
            if item[method] then pcall(function() item[method](item, value) end) end
        end
        -- These are authoritative absolute numbers, not a second multiplication.
        -- Preserve everything outside the existing enhancement-specific fields.
        for _, field in ipairs({
            "RPG_BaseMinDamage", "RPG_BaseMaxDamage", "RPG_BaseConditionMax",
            "RPG_BaseMaxRange", "RPG_BaseWeaponLength", "RPG_BaseMaxHitCount",
            "RPG_BaseSharpness", "RPG_BaseHeadCondition"
        }) do
            if type(args[field]) == "number" then md[field] = args[field] end
        end
        if args.baseSaved == true then md.RPGEnhanceBaseSaved = true end
        if type(args.originalName) == "string" then md.RPGOriginalName = args.originalName end
        md.RPGEnhanceLevel = level
        setNumber("setMinDamage", args.minDamage)
        setNumber("setMaxDamage", args.maxDamage)
        setNumber("setConditionMax", args.conditionMax)
        setNumber("setCondition", args.condition)
        setNumber("setMaxRange", args.maxRange)
        -- Server-side enhancement never changes firearm physical length.
        if not (item.isRanged and item:isRanged()) then
            setNumber("setWeaponLength", args.weaponLength)
        end
        setNumber("setMaxHitCount", args.maxHitCount)
        if item.setSharpness then
            setNumber("setSharpness", args.sharpness)
        else
            setNumber("setSharpnessMod", args.sharpness)
        end
        setNumber("setHeadCondition", args.headCondition)
        if type(args.name) == "string" and item.setName then
            pcall(function() item:setName(args.name) end)
        end

        -- Immediately refresh the RPG item information window if it is open.
        local ui = RPG_ItemInfoPanel and RPG_ItemInfoPanel.instance
        if ui and ui.item == item and ui.getIsVisible and ui:getIsVisible() then
            if ui.titleLabel and ui.titleLabel.setName and item.getName then
                ui.titleLabel:setName(item:getName())
            end
            ui:refreshAll()
        end
        return
    end

    if command == "EnhanceResult" then
        local ui = RPG_ItemInfoPanel.instance
        if ui and ui:getIsVisible() then
            local wantId = (ui.item and ui.item.getID and ui.item:getID()) or nil
            local gotId  = args.itemId
            if wantId and gotId and wantId ~= gotId then
                return
            end

            local result = {
                itemId   = args.itemId,
                success  = args.success == true,
                oldLv    = tonumber(args.oldLv) or 0,
                newLv    = tonumber(args.newLv) or 0,
                targetLv = tonumber(args.targetLv) or 0,
                mode     = tostring(args.mode or "normal"),
                reason   = tostring(args.reason or ""),
            }

            ui:receiveRitualResult(result)
        end
        return
    end
end

if Events and Events.OnServerCommand and Events.OnServerCommand.Add then
    Events.OnServerCommand.Add(OnServerCommand)
end

return true
