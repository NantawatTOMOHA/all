-------------------------------------------------
-- RPG_Client_MemoryStoneContextMenu.lua
-- ✅ B42 인벤 우클릭 메뉴 등록
-- ✅ Memory Save / Memory Restore
-- ✅ Restore는 확인창(아이템 소모 경고) 후 실행
-- ✅ Normal/Rare/Legendary 모두 메뉴 표시
-- ✅ 모든 문구는 번역(getText) 사용
-------------------------------------------------

require "ISUI/ISModalDialog"

local MODULE = "RPGMemoryStone"

local function dbg(msg)
    print("[RPG MemoryStone][CM] " .. tostring(msg))
end

-------------------------------------------------
-- Randombox에서 검증된 items 파싱
-------------------------------------------------
local function ExtractInventoryItems(items)
    local out = {}
    if not items then return out end

    if type(items) ~= "table" and items.size and items.get then
        for i = 0, items:size() - 1 do
            local v = items:get(i)
            if instanceof(v, "InventoryItem") then
                table.insert(out, v)
            elseif type(v) == "table" then
                if v.item and instanceof(v.item, "InventoryItem") then
                    table.insert(out, v.item)
                elseif v.items then
                    for _, it in ipairs(v.items) do
                        if instanceof(it, "InventoryItem") then
                            table.insert(out, it)
                        end
                    end
                end
            end
        end
        return out
    end

    for _, v in ipairs(items) do
        if instanceof(v, "InventoryItem") then
            table.insert(out, v)
        elseif type(v) == "table" then
            if v.item and instanceof(v.item, "InventoryItem") then
                table.insert(out, v.item)
            end
            if v.items then
                for _, it in ipairs(v.items) do
                    if instanceof(it, "InventoryItem") then
                        table.insert(out, it)
                    end
                end
            end
        end
    end

    return out
end

-------------------------------------------------
-- MemoryStone 타입 / 복구율
-------------------------------------------------
local MEMORY_STONE_TYPES = {
    Memory_Stone_Normal    = true,
    Memory_Stone_Rare      = true,
    Memory_Stone_Legendary = true,
}

local MEMORY_STONE_RATE_TEXT = {
    Memory_Stone_Normal    = "50%",
    Memory_Stone_Rare      = "70%",
    Memory_Stone_Legendary = "100%",
}

local function isMemoryStone(item)
    return item and item.getType and MEMORY_STONE_TYPES[item:getType()] == true
end

local function getRestoreRateText(item)
    return item and item.getType and MEMORY_STONE_RATE_TEXT[item:getType()] or ""
end

local function getItemId(item)
    if not item or not item.getID then return nil end
    local ok, id = pcall(function() return item:getID() end)
    if ok then return id end
    return nil
end

-------------------------------------------------
-- ✅ Restore 확인창 (번역 사용)
-------------------------------------------------
local function ShowRestoreConfirm(pl, itemId, rateText)
    if not pl or not itemId then return end

    local text =
        getText("UI_MemoryStone_RestoreConfirm_Title") .. "\n" ..
        getText("UI_MemoryStone_RestoreConfirm_Consume") .. "\n\n" ..
        getText("UI_MemoryStone_RestoreConfirm_Rate", rateText)

    local modal = ISModalDialog:new(
        0, 0, 420, 180,
        text,
        true,
        nil,
        function(_, button)
            if button and button.internal == "YES" then
                dbg("Restore CONFIRMED -> " .. tostring(itemId))
                sendClientCommand(pl, MODULE, "Restore", { itemId = itemId })
            else
                dbg("Restore CANCELED")
            end
        end
    )

    modal:initialise()
    modal:addToUIManager()
    modal.moveWithMouse = true
end

-------------------------------------------------
-- 인벤 우클릭 메뉴
-------------------------------------------------
local function OnFillInventoryObjectContextMenu(playerNum, context, items)
    do return end   -- Survivor PDA 1.0.4e: Memory Stones are retired: no Save / Restore
    local pl = getSpecificPlayer(playerNum)
    if not pl or (pl.isDead and pl:isDead()) then return end

    local list = ExtractInventoryItems(items)
    if not list or #list == 0 then return end

    local stone = nil
    for _, it in ipairs(list) do
        if isMemoryStone(it) then
            stone = it
            break
        end
    end
    if not stone then return end

    local itemId = getItemId(stone)
    if not itemId then return end

    context:addOption(getText("UI_MemoryStone_Save") or "Memory Save", stone, function()
        sendClientCommand(pl, MODULE, "Save", { itemId = itemId })
    end)

    context:addOption(getText("UI_MemoryStone_Restore") or "Memory Restore", stone, function()
        local rateText = getRestoreRateText(stone)
        ShowRestoreConfirm(pl, itemId, rateText)
    end)
end

Events.OnFillInventoryObjectContextMenu.Add(OnFillInventoryObjectContextMenu)

-------------------------------------------------
-- 서버에서 저장 확정된 메모리스톤 이름/데이터 즉시 갱신
-- 변경 대상은 현재 소유자의 동일 ID + 동일 FullType 아이템만.
-- 삭제/재생성/드롭 없이 기존 인벤토리 객체를 수정합니다.
-------------------------------------------------
local function OnMemoryStoneServerCommand(module, command, args)
    if module ~= MODULE or command ~= "SavedItemSnapshot" or type(args) ~= "table" then return end

    local player = getPlayer and getPlayer() or nil
    if not player or not player.getInventory then return end
    local inv = player:getInventory()
    if not inv then return end

    local id = tonumber(args.itemId)
    if not id or type(args.fullType) ~= "string" or type(args.name) ~= "string" then return end
    if args.name == "" then return end
    local typeName = args.fullType:match("^[^%.]+%.(.+)$")
    if not typeName or not MEMORY_STONE_TYPES[typeName] then return end

    local stone = nil
    if inv.getItemWithID then
        local ok, candidate = pcall(function() return inv:getItemWithID(id) end)
        if ok then stone = candidate end
    end
    if not stone and inv.getItemsFromType then
        local list = inv:getItemsFromType(typeName)
        if list then
            for i = 0, list:size() - 1 do
                local candidate = list:get(i)
                if candidate and candidate.getID and candidate:getID() == id then
                    stone = candidate
                    break
                end
            end
        end
    end
    if not stone or not stone.getID or not stone.getFullType
        or stone:getID() ~= id or stone:getFullType() ~= args.fullType then return end

    local md = stone.getModData and stone:getModData() or nil
    if not md then return end
    local level = tonumber(args.savedLevel)
    if not level or level < 1 or level ~= math.floor(level) then return end

    -- Server-authoritative, absolute snapshot (not incremental XP awards).
    md.IsCharged = args.isCharged == true
    md.SavedLevel = level
    if type(args.originalName) == "string" and args.originalName ~= "" then
        md.OriginalName = args.originalName
    end
    local memory = md.MemoryStone or {}
    if type(args.xp) == "number" then memory.xp = args.xp end
    if type(args.totalXP) == "number" then memory.totalXP = args.totalXP end
    if type(args.savedAt) == "string" then memory.savedAt = args.savedAt end
    if type(args.perks) == "table" then
        memory.perks = {}
        for perk, amount in pairs(args.perks) do
            if type(perk) == "string" and type(amount) == "number" then
                memory.perks[perk] = amount
            end
        end
    end
    md.MemoryStone = memory

    if stone.setName then stone:setName(args.name) end

    -- Inventory panels can cache displayed names; mark them dirty once.
    if ISInventoryPage and ISInventoryPage.dirtyUI then
        pcall(ISInventoryPage.dirtyUI)
    end
end

Events.OnServerCommand.Add(OnMemoryStoneServerCommand)

dbg("context menu loaded")
