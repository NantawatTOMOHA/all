--===============================================================
-- RPG_Server_UnhappyRecoveryFactor.lua
-- SERVER ONLY: Unhappiness(우울/불행) 0으로 감소 가속
--
-- B42.13 기준:
--  - CharacterStat.UNHAPPINESS (0 ~ 100) 를 stats에서 읽고/쓴다.
--  - getWorldAgeHours() 기반 (배속 포함)
--
-- st.factors.unhappyRecovery:
--  - 1.0 = 변화 없음
--  - 1.1 = +10% 수준의 추가 회복 (아래 BASE_RATE로 튜닝)
--===============================================================

local MODULE = "RPGSkillTree"
local _pcall = pcall

-- ✅ 시간당 기본 회복량(튜닝 포인트)
-- factor가 1.0이면 0 회복
-- factor가 1.3이면 (0.3 * BASE_RATE) 만큼 시간당 감소
local BASE_UNHAPPY_RECOVERY_PER_HOUR = 100.0

-- 플레이어별 마지막 업데이트 시간
local lastTime = {}

local function isServerSide()
    local c = (type(isClient) == "function") and isClient() or false
    local s = (type(isServer) == "function") and isServer() or false
    return s or (not c)
end

if not isServerSide() then
    return true
end

local function getKey(player)
    local id = player and player.getOnlineID and player:getOnlineID()
    if id and id ~= -1 then return id end
    return tostring(player)
end

local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.unhappyRecovery
    if type(f) ~= "number" then return 1.0 end
    if f < 1.0 then f = 1.0 end
    return f
end

local function clamp0_100(v)
    if v < 0 then return 0 end
    if v > 100 then return 100 end
    return v
end

local idle = setmetatable({}, { __mode = 'k' })   -- Survivor PDA 1.0.4
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end

    -- 1) factor 읽기
    local factor = getFactor(player)
    if factor <= 1.0 then
        -- Survivor PDA 1.0.4: no clock reads every frame; the time baseline restarts once a node sets a factor
        idle[player] = true
        return
    end
    if idle[player] then idle[player] = nil; lastTime[getKey(player)] = nil end

    -- 2) 시간 계산 (배속 포함)
    local gt = getGameTime and getGameTime() or nil
    if not gt then return end
    local now = gt:getWorldAgeHours()

    local key = getKey(player)
    if lastTime[key] == nil then
        lastTime[key] = now
        return
    end

    local dt = now - lastTime[key]
    if dt <= 0 then return end
    lastTime[key] = now

    -- 3) UNHAPPINESS 읽기/쓰기 (42.13 정석)
    local stats = player.getStats and player:getStats() or nil
    if not stats or not CharacterStat or not CharacterStat.UNHAPPINESS then return end

    local okU, cur = _pcall(function()
        return stats:get(CharacterStat.UNHAPPINESS)
    end)
    if not okU or type(cur) ~= "number" then return end
    cur = clamp0_100(cur)
    if cur <= 0 then return end

    -- 4) 회복량 = (factor-1) * BASE_RATE * dt
    local recoverPerHour = (factor - 1.0) * BASE_UNHAPPY_RECOVERY_PER_HOUR
    if recoverPerHour <= 0 then return end

    local recover = recoverPerHour * dt
    local newV = clamp0_100(cur - recover)
    if newV == cur then return end   -- Survivor PDA v0.10.115: written only when it changes

    _pcall(function()
        stats:set(CharacterStat.UNHAPPINESS, newV)
    end)
end

local function OnTick()
    local ops = getOnlinePlayers()
    if ops then
        for i=0, ops:size()-1 do
            applyToPlayer(ops:get(i))
        end
    else
        applyToPlayer(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,5,'UnhappyFactor')   -- Survivor PDA 1.0.7: every 5th tick
return true
