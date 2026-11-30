-------------------------------------------------
-- RPG_Server_PainFactor.lua
-- SERVER ONLY: apply st.factors.painRecovery to Pain decrease (recovery only)
-- 방식: "감소분(통증 감소)만" factor 적용
-- Pain 범위: 0~100
-- ✅ B42.13: stats:get(CharacterStat.PAIN) / stats:set(CharacterStat.PAIN, v)
-------------------------------------------------

local MODULE = "RPGSkillTree"
local _pcall = pcall
local lastPain = {}

-------------------------------------------------
-- ✅ 서버 전용 가드 (전용서버/싱글 true)
-------------------------------------------------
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

-- st.factors.painRecovery:
-- 1.0 = 변화 없음
-- 1.2 = 통증 감소량 +20%
-- 2.0 = 통증 감소량 2배
local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.painRecovery
    if type(f) ~= "number" then return 1.0 end
    return f
end

local function clamp0_100(v)
    if v == nil then return nil end
    if v < 0 then v = 0 end
    if v > 100 then v = 100 end
    return v
end

-------------------------------------------------
-- ✅ Pain read/write (B42.13) : CharacterStat.PAIN
-------------------------------------------------
local function getPain(player)
    local stats = player and player.getStats and player:getStats() or nil
    if not stats then return nil end
    if not CharacterStat or not CharacterStat.PAIN then return nil end

    local ok, v = _pcall(function()
        return stats:get(CharacterStat.PAIN)
    end)

    if ok and type(v) == "number" then
        return v
    end
    return nil
end

local function setPain(player, v)
    local stats = player and player.getStats and player:getStats() or nil
    if not stats then return end
    if not CharacterStat or not CharacterStat.PAIN then return end

    v = clamp0_100(v)
    if v == nil then return end

    _pcall(function()
        stats:set(CharacterStat.PAIN, v)
    end)
end

-------------------------------------------------
-- ✅ 감소분(통증 회복)만 factor 적용
-- change < 0 일 때만: newV = prev + change*factor
-------------------------------------------------
-- Survivor PDA 1.0.4: a factor of 1 changes nothing: no engine reads every frame while no node sets one; the
-- baseline restarts once a node does.
local idle = setmetatable({}, { __mode = 'k' })
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end
    if getFactor(player) == 1.0 then idle[player] = true; return end
    if idle[player] then idle[player] = nil; lastPain[getKey(player)] = nil end

    local cur = getPain(player)
    if cur == nil then return end
    cur = clamp0_100(cur)

    local key = getKey(player)
    if lastPain[key] == nil then
        lastPain[key] = cur
        return
    end

    local prev = lastPain[key]
    local change = cur - prev

    local factor = getFactor(player)
    local newV = cur

    -- ✅ 통증이 "감소"한 구간만 회복 배율 적용
    -- 예: prev=50 -> cur=48 (change=-2)
    -- factor=1.5 => newV = 50 + (-2*1.5) = 47
    if change < 0 and type(factor) == "number" and factor ~= 1.0 then
        newV = prev + (change * factor)
    end

    newV = clamp0_100(newV)
    if newV ~= cur then setPain(player, newV) end   -- Survivor PDA v0.10.115: written only when it changes
    lastPain[key] = newV
end

local function resetPlayer(player)
    if not player then return end
    local key = getKey(player)
    lastPain[key] = nil
end

Events.OnCreatePlayer.Add(resetPlayer)
Events.OnPlayerDeath.Add(resetPlayer)

local function OnTick()
    local ops = getOnlinePlayers()
    if ops then
        for i = 0, ops:size() - 1 do
            applyToPlayer(ops:get(i))
        end
    else
        applyToPlayer(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,5,'PainFactor')   -- Survivor PDA 1.0.7: every 5th tick
return true
