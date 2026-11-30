-------------------------------------------------
-- RPG_MemoryStone_DropOnKill.lua (SERVER)
-- ✅ MemoryStone 노드 보유 시에만 드랍
-- ✅ 좀비 처치 시 확률로 Memory Stone 지급 (MP 안전)
-- ✅ Normal / Rare / Legendary 확률
-- ✅ 드랍 시 Say(클라 말풍선) 지원
-- ✅ 추가:
--   - Legendary 드랍 시 모든 플레이어에게 영어 말풍선 브로드캐스트
-------------------------------------------------

local MODULE = "RPGSkillTree"
local ItemFind = require("RPG_Shared_ItemFindChance")

local function dbg(msg)
    print("[RPG MemoryStone][Drop] " .. tostring(msg))
end

-- ✅ 서버 전용 가드
local function isServerSide()
    local c = (type(isClient) == "function") and isClient() or false
    local s = (type(isServer) == "function") and isServer() or false
    return s or (not c)  -- 전용서버/싱글 true
end

if not isServerSide() then
    return
end

-------------------------------------------------
-- ✅ 드랍 확률 (per kill)
-- 테스트는 여기 숫자만 올리면 됨
-------------------------------------------------
-- Total drop chance is configurable in the sandbox (percentage).
-- Default 0.18% preserves the original 0.01 / 0.07 / 0.10 tier odds.
local function memoryStoneDropPercent()
    do return 0 end   -- Survivor PDA 1.0.4e: Memory Stones are retired (no drops)
    local group = SandboxVars and SandboxVars.RPGSkillTree
    local value = tonumber(group and group.MemoryStoneDropPercent)
    if not value or value ~= value or value == math.huge or value == -math.huge then
        return 0.18
    end
    return math.max(0, math.min(100, value))
end

local STONE_FULLTYPE = {
    Normal    = "RPGSkillTree.Memory_Stone_Normal",
    Rare      = "RPGSkillTree.Memory_Stone_Rare",
    Legendary = "RPGSkillTree.Memory_Stone_Legendary",
}

-------------------------------------------------
-- ✅ Say 메시지 보내기 (RandomboxSay 방식)
-------------------------------------------------
local function sayToPlayer(player, text)
    if not player or type(text) ~= "string" or text == "" then return end
    if sendServerCommand then
        sendServerCommand(player, "RPGSkillTree", "MemoryStoneSay", { text = text })
    end
end

-------------------------------------------------
-- ✅ (추가) 모든 플레이어에게 말풍선 브로드캐스트
-------------------------------------------------
local function sayToAllPlayers(text)
    if not text or text == "" then return end
    if not sendServerCommand then return end

    local plist = getOnlinePlayers and getOnlinePlayers() or nil
    if not plist then return end

    for i = 0, plist:size() - 1 do
        local p = plist:get(i)
        if p then
            sendServerCommand(p, "RPGSkillTree", "MemoryStoneSay", { text = tostring(text) })
        end
    end
end

-------------------------------------------------
-- ✅ MemoryStone 노드 보유 체크(방어적)
-------------------------------------------------
local function hasMemoryStone(player)
    if not player or not player.getModData then return false end
    local md = player:getModData()
    if not md then return false end

    local st = md[MODULE]
    if not st then return false end

    -- 가장 유력: st.nodes["MemoryStone"]
    local nodes = st.nodes
    if nodes and nodes["MemoryStone"] ~= nil then
        local v = nodes["MemoryStone"]
        if v == true then return true end
        if tonumber(v) and tonumber(v) > 0 then return true end
    end

    -- 혹시 다른 형태 저장 방어
    if st.MemoryStone == true then return true end
    if tonumber(st.MemoryStone) and tonumber(st.MemoryStone) > 0 then return true end

    return false
end

-------------------------------------------------
-- ✅ 인벤 지급 + 동기화(B42.13)
-------------------------------------------------
local function giveStone(player, fullType)
    if not player or not fullType then return nil end
    local inv = player:getInventory()
    if not inv then return nil end

    local item = inv:AddItem(fullType)
    dbg("Give " .. tostring(fullType) .. " => " .. tostring(item))

    -- MP 즉시 동기화 (B42.13)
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
-- ✅ 드랍 티어 결정(1번 롤로 1개만)
-------------------------------------------------
local function pickTier(player)
    local total = ItemFind.boost(memoryStoneDropPercent() / 100,player) -- 0..1
    if total <= 0 then return nil end
    -- Keep original legendary:rare:normal ratio 1:7:10.
    local sumLegendary = total / 18
    local sumRare = total * 8 / 18
    local r
    if ZombRandFloat then
        r = ZombRandFloat(0.0, 1.0)
    else
        r = ZombRand(1000000) / 1000000.0
    end

    if r < sumLegendary then
        return "Legendary"
    elseif r < sumRare then
        return "Rare"
    elseif r < total then
        return "Normal"
    end

    return nil
end

-------------------------------------------------
-- ✅ 이벤트: 좀비 사망 시
-------------------------------------------------
local function onZombieDead(zombie)
    if type(isMultiplayer) == 'function' and not isMultiplayer() then return end -- SP client poll owns drops
    if not zombie then return end

    -- killer 찾기(방어)
    local killer = nil
    if zombie.getAttackedBy then killer = zombie:getAttackedBy() end
    if not killer and zombie.getLastHitBy then killer = zombie:getLastHitBy() end

    if not killer or not instanceof(killer, "IsoPlayer") then return end
    if killer.isDead and killer:isDead() then return end
    if not require('PRPGE_KillGuard').First(zombie, 'memory') then return end   -- Survivor PDA 1.0.3: one roll per real death

    -- ✅ MemoryStone 노드 없으면 드랍 없음
    if not hasMemoryStone(killer) then return end

    local tier = pickTier(killer)
    if not tier then return end

    local fullType = STONE_FULLTYPE[tier]
    if not fullType then return end

    dbg("DROP! tier=" .. tostring(tier) .. " to " .. tostring(killer.getUsername and killer:getUsername()))
    local item = giveStone(killer, fullType)
    if item then
        -- ✅ 드랍 확인용 Say
        if tier == "Legendary" then
            sayToPlayer(killer, "!!! Legendary Memory Stone !!!")

            -- ✅ (추가) 전체 브로드캐스트(영어)
            sayToAllPlayers("Someone has obtained a Legendary Memory Stone.")
        elseif tier == "Rare" then
            sayToPlayer(killer, "!! Rare Memory Stone !!")
        else
            sayToPlayer(killer, "!Memory Stone found.!")
        end
    end
end

-- 이벤트 등록(빌드별 방어)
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
    else
        dbg("WARN: no suitable zombie death event found")
    end
end
