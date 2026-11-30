-------------------------------------------------
-- RPG_Client_RitualScrollContextMenu.lua
-- Ritual Scroll 우클릭 메뉴 + 확인창 → 서버 소환 요청
-------------------------------------------------

local MODULE = "RPGSummonScroll"   -- 서버 스크립트 MODULE 이랑 맞춰줘

require "ISUI/ISInventoryPaneContextMenu"
require "ISUI/ISModalDialog"

local function dbg(msg)
    print("[RPG RitualScroll][CM] " .. tostring(msg))
end

-------------------------------------------------
-- B42 items 파라미터 호환: InventoryItem 리스트로 추출
-------------------------------------------------
local function ExtractInventoryItems(items)
    local out = {}
    if not items then return out end

    -- ArrayList 스타일
    if type(items) ~= "table" and items.size and items.get then
        for i = 0, items:size() - 1 do
            local v = items:get(i)
            if instanceof(v, "InventoryItem") then
                table.insert(out, v)
            elseif type(v) == "table" then
                if v.item and instanceof(v.item, "InventoryItem") then
                    table.insert(out, v.item)
                elseif v.items and type(v.items) == "table" then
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

    -- 일반 lua table 스타일
    for _, v in ipairs(items) do
        if instanceof(v, "InventoryItem") then
            table.insert(out, v)
        elseif type(v) == "table" then
            if v.item and instanceof(v.item, "InventoryItem") then
                table.insert(out, v.item)
            end
            if v.items and type(v.items) == "table" then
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
-- Ritual Scroll 판별
-- fullType: RPGSkillTree.Ritual_Scroll
-------------------------------------------------
local function isRitualScroll(item)
    if not item or not item.getFullType then return false end
    return item:getFullType() == "RPGSkillTree.Ritual_Scroll"
end

-------------------------------------------------
-- 서버로 소환 의식 요청
-------------------------------------------------
local function sendRitualSummon(player, item)
    if not player or not sendClientCommand then return end

    local args = {}
    if item and item.getID then
        args.itemId = item:getID()  -- 서버에서 스크롤 소모하려면 사용
    end

    sendClientCommand(player, MODULE, "SummonRequest", args)
end

-------------------------------------------------
-- 인벤 우클릭 메뉴
-------------------------------------------------
local function OnFillInventoryObjectContextMenu(playerNum, context, items)
    local pl = getSpecificPlayer(playerNum)
    if not pl or (pl.isDead and pl:isDead()) then return end
    if not context or not items then return end

    local list = ExtractInventoryItems(items)
    if not list or #list == 0 then return end

    -- 선택된 것 중 Ritual Scroll 찾기 (첫 번째만 사용)
    local scroll = nil
    for _, it in ipairs(list) do
        if isRitualScroll(it) then
            scroll = it
            break
        end
    end
    if not scroll then return end

    -------------------------------------------------
    -- ✅ 우클릭 메뉴: "Perform Ritual"
    -------------------------------------------------
    local optionText = "Perform Ritual"   -- 의식 진행하기 (영어 메뉴 이름)
    context:addOption(
        optionText,
        scroll,
        function(item)
            -- 확인창 텍스트 (한국어)
            local text = "This item is a ritual scroll that summons 100 zombies at your current location.\nAre you sure??"

            local modal = ISModalDialog:new(
                0, 0,
                420, 160,
                text,
                true,           -- yes / no
                nil,
                function(_, button)
                    if button and button.internal == "YES" then
                        sendRitualSummon(pl, item)
                        dbg("Ritual confirmed -> send SummonRequest")
                    else
                        dbg("Ritual canceled")
                    end
                end
            )
            modal:initialise()
            modal:addToUIManager()
        end
    )

    dbg("Ritual Scroll context menu added")
end

Events.OnFillInventoryObjectContextMenu.Add(OnFillInventoryObjectContextMenu)

dbg("ritual scroll context menu loaded")
