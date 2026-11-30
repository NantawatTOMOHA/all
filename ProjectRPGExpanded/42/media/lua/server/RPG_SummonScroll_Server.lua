local MODULE = "RPGSummonScroll"

local function isServerSide()
    local c = (type(isClient) == "function") and isClient() or false
    local s = (type(isServer) == "function") and isServer() or false
    return s or (not c)
end

if not isServerSide() then
    return
end

local function dbg(msg)
    print("[RPG SummonScroll][SV] " .. tostring(msg))
end

-------------------------------------------------
-- 🔹 소환 스크롤 FullType
-------------------------------------------------
local SCROLL_FULLTYPE = "RPGSkillTree.Ritual_Scroll"

-------------------------------------------------
-- 🔹 스크롤 1개 소비 + MP 동기화
-------------------------------------------------
local function consumeOneScroll(player)
    if not player or player:isDead() then return false end

    local inv = player:getInventory()
    if not inv then return false end

    local items = inv:getItems()
    if not items then return false end

    local target = nil
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it and it.getFullType and it:getFullType() == SCROLL_FULLTYPE then
            target = it
            break
        end
    end

    if not target then
        dbg("No Ritual_Scroll found to consume.")
        return false
    end

    -- 인벤에서 제거
    inv:Remove(target)

    -- MP 동기화 (B42 스타일)
    if player.sendRemoveItemFromContainer then
        pcall(function()
            player:sendRemoveItemFromContainer(inv, target)
        end)
    elseif sendRemoveItemFromContainer then
        pcall(function()
            sendRemoveItemFromContainer(inv, target)
        end)
    end

    dbg("Consumed one Ritual_Scroll.")
    return true
end

-------------------------------------------------
-- 대기열: { x,y,z, triggerTime }
-------------------------------------------------
local pendingSummons = {}

local function addSummon(player)
    if not player or player:isDead() then return end

    -- 🔹 스크롤 소비 실패 시 소환도 취소
    if not consumeOneScroll(player) then
        return
    end

    local square = player:getSquare()
    if not square then return end

    local x = square:getX()
    local y = square:getY()
    local z = square:getZ()

    local gt = getGameTime()
    local nowH = gt:getWorldAgeHours()

    -- ⏱ 50초 후: 50초 = 50 / 3600 시간
    -- (5초로 하고 싶으면 50.0 대신 5.0 으로 바꾸면 됨)
    local triggerTime = nowH + (100.0 / 3600.0)

    table.insert(pendingSummons, {
        x = x, y = y, z = z,
        triggerTime = triggerTime,
    })

    dbg(string.format("Summon registered at (%d,%d,%d), +50s", x, y, z))
end

-------------------------------------------------
-- 실제 좀비 스폰
-------------------------------------------------
local function spawnZombiesAt(x, y, z, count)
    local cell = getCell()
    if not cell then return end

    count = count or 100
    if count <= 0 then return end

    -- B42 addZombiesInOutfit 시그니처:
    -- addZombiesInOutfit(x, y, z, count, outfitName, radius)
    local outfitName = "Default"  -- 원하면 다른 아웃핏 이름으로 변경 가능
    local radius     = 5          -- 이 반경 안에 흩어져서 스폰

    for i = 1, count do
        local zx = x + ZombRand(-5, 6) -- -5 ~ +5
        local zy = y + ZombRand(-5, 6)
        addZombiesInOutfit(zx, zy, z or 0, 1, outfitName, radius)
    end

    dbg(string.format("Spawned %d zombies around (%d,%d,%d)", count, x, y, z or 0))
end

-------------------------------------------------
-- 매 틱마다 대기열 체크
-------------------------------------------------
local function OnTick()
    if #pendingSummons == 0 then return end

    local gt = getGameTime()
    local nowH = gt:getWorldAgeHours()

    local remain = {}
    for _, entry in ipairs(pendingSummons) do
        if nowH >= entry.triggerTime then
            spawnZombiesAt(entry.x, entry.y, entry.z, 100)
        else
            table.insert(remain, entry)
        end
    end

    pendingSummons = remain
end

require('PRPGE_Tick').Add(OnTick,30,'SummonScroll')   -- Survivor PDA 1.0.7: twice a second

-------------------------------------------------
-- Client → Server 명령 수신
-------------------------------------------------
local function OnClientCommand(module, command, player, args)
    if module ~= MODULE then return end
    args = args or {}

    if command == "SummonRequest" then
        -- 여기서 조건(관리자, 특정 노드 보유 등)도 추가 가능
        addSummon(player)
    end
end

Events.OnClientCommand.Add(OnClientCommand)

dbg("server loaded")
return true
