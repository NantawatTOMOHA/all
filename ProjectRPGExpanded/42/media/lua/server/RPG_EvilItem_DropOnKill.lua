-------------------------------------------------
-- RPG_EvilItem_DropOnKill.lua (SERVER)
-- ✅ Evil Item 드랍 시스템
-- ✅ 노드 보유 시에만 드랍
-- ✅ 좀비 처치 시 확률 드랍 (MP SAFE)
-- ✅ Evil_Sacrifice 획득 시 전체 브로드캐스트
-------------------------------------------------

local MODULE = "RPGSkillTree"
local EvilChance = require("RPG_Shared_EvilDropChance")
local ItemFind = require("RPG_Shared_ItemFindChance")

-------------------------------------------------
-- 서버 전용 가드
-------------------------------------------------
local function isServerSide()
    local c = (type(isClient) == "function") and isClient() or false
    local s = (type(isServer) == "function") and isServer() or false
    return s or (not c)
end

if not isServerSide() then
    return
end

-------------------------------------------------
-- 드랍 확률 설정 (per kill)
-------------------------------------------------
local DROP_ITEMS = { "Evil_Blood", "Evil_Soul", "Evil_Sacrifice" }

-------------------------------------------------
-- 아이템 FullType
-------------------------------------------------
local ITEM_FULLTYPE = {
    Evil_Blood     = "RPGSkillTree.Evil_Blood",
    Evil_Soul      = "RPGSkillTree.Evil_Soul",
    Evil_Sacrifice = "RPGSkillTree.Evil_Sacrifice",
}

-------------------------------------------------
-- 노드 이름 매핑
-------------------------------------------------
local NODE_REQUIRE = {
    Evil_Blood     = "BloodCollector",
    Evil_Soul      = "SoulCollector",
    Evil_Sacrifice = "SacrificeCollector",
}

-------------------------------------------------
-- 디버그
-------------------------------------------------
local function dbg(msg)
    print("[RPG EvilDrop][SV] " .. tostring(msg))
end

-------------------------------------------------
-- 플레이어 노드 보유 체크
-------------------------------------------------
local function hasNode(player, nodeName)
    if not player or not player.getModData then return false end
    local md = player:getModData()
    if not md then return false end

    local st = md[MODULE]
    if not st then return false end

    local nodes = st.nodes
    if not nodes then return false end

    local v = nodes[nodeName]
    if v == true then return true end
    if tonumber(v) and tonumber(v) > 0 then return true end

    return false
end

-------------------------------------------------
-- 확률 롤
-------------------------------------------------
local function rollChance(p)
    if ZombRandFloat then
        return ZombRandFloat(0.0, 1.0) < p
    end
    return (ZombRand(1000000) / 1000000) < p
end

-------------------------------------------------
-- 인벤 지급 + MP 동기화
-------------------------------------------------
local function giveItem(player, fullType)
    if not player or not fullType then return nil end
    local inv = player:getInventory()
    if not inv then return nil end

    local item = inv:AddItem(fullType)
    if item then
        if player.sendAddItemToContainer then
            player:sendAddItemToContainer(inv, item)
        elseif sendAddItemToContainer then
            sendAddItemToContainer(inv, item)
        end
    end

    return item
end

-------------------------------------------------
-- Say (개인)
-------------------------------------------------
local function sayToPlayer(player, text)
    if not player or not text then return end
    if sendServerCommand then
        sendServerCommand(player, MODULE, "EnhanceSay", { text = tostring(text) })
    end
end

-------------------------------------------------
-- Say (전체 브로드캐스트)
-------------------------------------------------
local function sayToAll(text)
    if not sendServerCommand then return end
    local list = getOnlinePlayers and getOnlinePlayers()
    if not list then return end

    for i = 0, list:size() - 1 do
        local p = list:get(i)
        if p then
            sendServerCommand(p, MODULE, "EnhanceSay", { text = tostring(text) })
        end
    end
end

-------------------------------------------------
-- ✅ 획득 말풍선(자기 자신)
-------------------------------------------------
local function sayEvilGetToSelf(player, key)
    if not player then return end

    if key == "Evil_Soul" then
        sayToPlayer(player, "You obtained an Evil Soul. Lucky day.")
    elseif key == "Evil_Sacrifice" then
        sayToPlayer(player, "You obtained an Evil Sacrifice. Lucky day.")
    end
end

-------------------------------------------------
-- 좀비 사망 이벤트
-------------------------------------------------
local function onZombieDead(zombie)
    if type(isMultiplayer) == 'function' and not isMultiplayer() then return end -- SP client poll owns drops
    if not zombie then return end

    local killer = nil
    if zombie.getAttackedBy then killer = zombie:getAttackedBy() end
    if not killer and zombie.getLastHitBy then killer = zombie:getLastHitBy() end

    if not killer or not instanceof(killer, "IsoPlayer") then return end
    if killer.isDead and killer:isDead() then return end
    if not require('PRPGE_KillGuard').First(zombie, 'evil') then return end   -- Survivor PDA 1.0.3: one roll per real death

    -------------------------------------------------
    -- Evil Item 개별 롤 (독립)
    -------------------------------------------------
    for _, key in ipairs(DROP_ITEMS) do
        local needNode = NODE_REQUIRE[key]
        if hasNode(killer, needNode) then
            if rollChance(ItemFind.boost(EvilChance.getProbability(key),killer)) then
                local item = giveItem(killer, ITEM_FULLTYPE[key])
                dbg("DROP " .. key .. " to " .. tostring(killer:getUsername()))

                -- ✅ Evil_Soul / Evil_Sacrifice: 자기 자신 말풍선
                if item then
                    sayEvilGetToSelf(killer, key)
                end

                -- ✅ Evil_Sacrifice 브로드캐스트
                if key == "Evil_Sacrifice" and item then
                    sayToAll("Someone has obtained an Evil Sacrifice.")
                end
            end
        end
    end
end

-------------------------------------------------
-- 이벤트 등록
-------------------------------------------------
if Events then
    if Events.OnZombieDead and Events.OnZombieDead.Add then
        Events.OnZombieDead.Add(onZombieDead)
        dbg("Hooked Events.OnZombieDead")
    elseif Events.OnCharacterDeath and Events.OnCharacterDeath.Add then
        Events.OnCharacterDeath.Add(function(chr)
            if chr and instanceof(chr, "IsoZombie") then
                onZombieDead(chr)
            end
        end)
        dbg("Hooked Events.OnCharacterDeath (fallback)")
    end
end

dbg("server loaded")
