-------------------------------------------------
-- RPG_Server_MemoryStone.lua
-- ✅ Manual Save / Manual Restore
-- ✅ MP SAFE: itemId 기반
-- ✅ B42 SAFE: Perks/Xp API 환경차 대응 (다중 fallback)
-- ✅ Restore 즉시 레벨업 롤오버
-- ✅ Restore 1회용 소모 + 즉시 동기화
-- ✅ Save 후 아이템 이름에 [Normal/Rare/Legendary]Memory Stone Lv.<현재레벨> 표시
-- ✅ 복구율: Normal 50% / Rare 70% / Legendary 100%
-- ❌ Restore 레벨 제한: 31레벨 이상 사용 불가
-------------------------------------------------

local MODULE = "RPGMemoryStone"

local State      = require "RPG_Server_State"
local LevelTable = require "RPG_Server_LevelTable"

local function svlog(...)
    print("[RPG MemoryStone][SV]", ...)
end

-------------------------------------------------
-- Restore 레벨 제한
-------------------------------------------------
local RESTORE_BLOCK_LEVEL = 31 -- 31레벨 이상 Restore 금지 (31 포함)

-------------------------------------------------
-- XP 반영 후 즉시 레벨업 롤오버
-------------------------------------------------
local function recalcLevel(d)
    if not d then return end
    d.level = tonumber(d.level) or 1
    d.xp    = tonumber(d.xp) or 0

    while d.level < LevelTable.MAX_LEVEL do
        local need = LevelTable.GetRequiredXP(d.level)
        if d.xp < need then break end

        d.xp = d.xp - need
        d.level = d.level + 1
        d.skillPoints = (tonumber(d.skillPoints) or 0) + 1
    end
end

-------------------------------------------------
-- MemoryStone 타입별 복구율
-------------------------------------------------
local RESTORE_RATE = {
    Memory_Stone_Normal    = 0.50,
    Memory_Stone_Rare      = 0.70,
    Memory_Stone_Legendary = 1.00,
}

local function getRestoreRate(stone)
    if not stone or not stone.getType then return 0 end
    return RESTORE_RATE[stone:getType()] or 0
end

-------------------------------------------------
-- ✅ Save 시 표시할 이름 생성: [Type]Memory Stone Lv.<현재레벨>
-------------------------------------------------
local function getPrefixByType(stone)
    if not stone or not stone.getType then return "[Normal]" end
    local t = stone:getType()
    if t == "Memory_Stone_Normal" then return "[Normal]" end
    if t == "Memory_Stone_Rare" then return "[Rare]" end
    if t == "Memory_Stone_Legendary" then return "[Legendary]" end
    return "[Normal]"
end

local function buildSavedName(stone, level)
    level = tonumber(level) or 1
    local prefix = getPrefixByType(stone)
    return string.format("%sMemory Stone Lv.%d", prefix, level)
end

local function ensureSavedNameWithLevel(player, stone)
    if not stone or not stone.getName or not stone.setName then return end
    local md = stone.getModData and stone:getModData()
    if not md then return end

    local curName = stone:getName() or ""

    -- 원본 이름 저장(최초 1회)
    if type(md.OriginalName) ~= "string" or md.OriginalName == "" then
        md.OriginalName = curName
    end

    -- 현재 RPG 레벨: State 기준(서버 authoritative)
    local d = State.Ensure(player)
    local lv = (d and tonumber(d.level)) or 1

    local newName = buildSavedName(stone, lv)

    if curName ~= newName then
        stone:setName(newName)
    end

    md.IsCharged = true
    md.SavedLevel = lv
end

local function restoreOriginalName(stone)
    if not stone or not stone.getName or not stone.setName then return end
    local md = stone.getModData and stone:getModData()
    if not md then return end

    local base = md.OriginalName
    if type(base) == "string" and base ~= "" then
        local cur = stone:getName()
        if cur ~= base then
            stone:setName(base)
        end
    end

    md.IsCharged = false
    md.SavedLevel = nil

    if stone.transmitModData then
        pcall(function() stone:transmitModData() end)
    end
end

-------------------------------------------------
-- inventory에서 itemId로 MemoryStone 찾기
-------------------------------------------------
local function findStoneById(player, itemId)
    if not player or not itemId then return nil end
    local inv = player:getInventory()
    if not inv then return nil end

    for typeName, _ in pairs(RESTORE_RATE) do
        local list = inv:getItemsFromType(typeName)
        if list then
            for i = 0, list:size() - 1 do
                local it = list:get(i)
                if it and it.getID and it:getID() == itemId then
                    return it
                end
            end
        end
    end
    return nil
end

-------------------------------------------------
-- player XP system 가져오기
-------------------------------------------------
local function getXpSystem(player)
    if not player or not player.getXp then return nil end
    local ok, xp = pcall(function() return player:getXp() end)
    if ok then return xp end
    return nil
end

-------------------------------------------------
-- Perk 전체 순회 (B42/환경차 대응)
-------------------------------------------------
local function ForEachPerk(callback)
    if not callback then return end

    if PerkFactory and PerkFactory.PerkList and PerkFactory.PerkList.size then
        for i = 0, PerkFactory.PerkList:size() - 1 do
            local perk = PerkFactory.PerkList:get(i)
            if perk then
                callback(perk, tostring(perk))
            end
        end
        return
    end

    if Perks and Perks.getMaxIndex and Perks.fromIndex then
        local ok, maxIdx = pcall(function() return Perks.getMaxIndex() end)
        if ok and maxIdx then
            for i = 0, maxIdx do
                local ok2, perk = pcall(function() return Perks.fromIndex(i) end)
                if ok2 and perk then
                    callback(perk, tostring(perk))
                end
            end
        end
    end
end

-------------------------------------------------
-- 아이템 제거 동기화 (B42 안전)
-------------------------------------------------
local function SyncRemoveItem(player, container, item)
    if not container or not item then return end

    if sendRemoveItemFromContainer then
        pcall(function()
            sendRemoveItemFromContainer(container, item)
        end)
    elseif player and player.sendRemoveItemFromContainer then
        pcall(function()
            player:sendRemoveItemFromContainer(container, item)
        end)
    end
end

-------------------------------------------------
-- Save 후 서버의 실제 아이템 필드/데이터를 동기화하고,
-- 소유 클라이언트의 기존 아이템 인스턴스에 이름을 즉시 반영.
-- 강화 아이템 스냅샷과 마찬가지로 ID + FullType으로 식별.
-------------------------------------------------
local function syncSavedStone(player, stone)
    if not player or not stone then return end

    -- Item name is a native inventory field, not an item modData field.
    -- transmitModData alone cannot update the owner's existing item name.
    if player.syncItemFields then
        pcall(function() player:syncItemFields(stone) end)
    end
    if player.syncItemModData then
        pcall(function() player:syncItemModData(stone) end)
    end
    if stone.transmitModData then
        pcall(function() stone:transmitModData() end)
    end

    if not sendServerCommand or not stone.getID or not stone.getFullType then return end
    local md = stone.getModData and stone:getModData() or nil
    if not md or type(md.MemoryStone) ~= "table" then return end
    local saved = md.MemoryStone

    sendServerCommand(player, MODULE, "SavedItemSnapshot", {
        itemId = stone:getID(),
        fullType = stone:getFullType(),
        name = stone.getName and stone:getName() or nil,
        originalName = md.OriginalName,
        savedLevel = tonumber(md.SavedLevel) or 1,
        isCharged = md.IsCharged == true,
        -- Explicit snapshot is also a fallback for MP clients whose modData
        -- packet arrives late. Use absolute XP; never re-add any experience.
        xp = tonumber(saved.xp) or 0,
        totalXP = tonumber(saved.totalXP) or 0,
        savedAt = saved.savedAt,
        perks = saved.perks,
    })
end

-------------------------------------------------
-- Save: 스냅샷 저장 (항상 100%)
-------------------------------------------------
local function SaveMemory(player, stone)
    if not player or not stone then return end

    local md = stone:getModData()
    md.MemoryStone = md.MemoryStone or {}
    local data = md.MemoryStone

    data.xp      = 0
    data.totalXP = 0
    data.perks   = {}
    data.savedAt = tostring(os.time())

    local d = State.Ensure(player)
    data.xp      = tonumber(d.xp) or 0
    data.totalXP = tonumber(d.totalXP) or 0

    local xpSys = getXpSystem(player)
    if xpSys and xpSys.getXP then
        ForEachPerk(function(perkObj, perkKey)
            local ok, xp = pcall(function() return xpSys:getXP(perkObj) end)
            if ok and xp and xp > 0 then
                data.perks[perkKey] = xp
            end
        end)
    end

    -- ✅ 저장 완료 표시 및 서버 확정 이름/데이터를 소유 클라에 즉시 반영.
    ensureSavedNameWithLevel(player, stone)
    syncSavedStone(player, stone)

    if sendServerCommand then
        sendServerCommand(player, "RPGSkillTree", "MemoryStoneSay", {
            text = "Memory Saved"
        })
    end

    svlog("Saved", "xp=" .. data.xp, "totalXP=" .. data.totalXP)
end

-------------------------------------------------
-- Restore: 복구율 적용 + 레벨 제한 + 즉시 레벨업 + 소모
-- ✅ RPG 스킬 경험치는 data.totalXP 기준으로만 복구
-------------------------------------------------
local function RestoreMemory(player, stone)
    if not player or not stone then return end

    local d = State.Ensure(player)
    local lvl = tonumber(d.level) or 1
    if lvl >= RESTORE_BLOCK_LEVEL then
        if sendServerCommand then
            sendServerCommand(player, "RPGSkillTree", "MemoryStoneSay", {
                text = "You can't restore memories at this level."
            })
        end
        return
    end

    local md = stone:getModData()
    local data = md and md.MemoryStone
    if not data then
        if sendServerCommand then
            sendServerCommand(player, "RPGSkillTree", "MemoryStoneSay", {
                text = "No memories stored"
            })
        end
        return
    end

    local rate = getRestoreRate(stone)
    if rate <= 0 then return end

    -------------------------------------------------
    -- 🔹 변경된 부분:
    --    - 기존: data.xp 와 data.totalXP 를 각각 비율 적용
    --    - 변경: "RPG 스킬 경험치"는 저장 당시 totalXP 비율만큼 회수
    --            => addTotalXP 를 새로 얻은 XP처럼 처리
    -------------------------------------------------
    local baseTotal = tonumber(data.totalXP) or 0
    local addTotal  = math.floor(baseTotal * rate + 0.5)

    if addTotal > 0 then
        -- totalXP 만큼의 XP를 새로 얻은 것처럼 적용
        d.xp      = (d.xp or 0) + addTotal
        d.totalXP = (d.totalXP or 0) + addTotal
        recalcLevel(d)
    end

    -- 개별 Perk XP 도 total 기준과 같은 비율로 복구 (이전과 동일)
    local xpSys = getXpSystem(player)
    if xpSys and xpSys.AddXP and data.perks then
        local map = {}
        ForEachPerk(function(perkObj, perkKey)
            map[perkKey] = perkObj
        end)

        for perkKey, xp in pairs(data.perks) do
            local perkObj = map[perkKey]
            local add = math.floor((xp or 0) * rate)
            if perkObj and add > 0 then
                pcall(function()
                    xpSys:AddXP(perkObj, add, false, false, true)
                end)
            end
        end
    end

    if sendServerCommand then
        sendServerCommand(player, "RPGSkillTree", "MemoryStoneSay", {
            text = "Memory Restored"
        })
    end

    -- ✅ 혹시 남아있을 경우를 대비해 원래 이름 복구 후 소모(안전)
    restoreOriginalName(stone)

    local container = stone:getContainer() or player:getInventory()
    if container then
        pcall(function() container:Remove(stone) end)
        SyncRemoveItem(player, container, stone)
    end

    svlog("Restored", "rate=" .. rate, "addTotalXP=" .. tostring(addTotal))
end

-------------------------------------------------
-- Client → Server router
-------------------------------------------------
local function OnClientCommand(module, command, player, args)
    if module ~= MODULE then return end
    args = args or {}

    local itemId = args.itemId
    if not itemId then return end

    local stone = findStoneById(player, itemId)
    if not stone then return end

    do return end   -- Survivor PDA 1.0.4e: Memory Stones are retired: Save / Restore refused
    if command == "Save" then
        SaveMemory(player, stone)
    elseif command == "Restore" then
        RestoreMemory(player, stone)
    end
end

Events.OnClientCommand.Add(OnClientCommand)

svlog("server loaded")
