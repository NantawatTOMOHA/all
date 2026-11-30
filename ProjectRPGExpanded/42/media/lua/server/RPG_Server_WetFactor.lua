-------------------------------------------------
-- RPG_Server_WetFactor.lua
-- SERVER ONLY: reduce WET increase (gain only)
-- 방식: "증가분만" factor 적용
-- WET 범위: 0 ~ 100
-- ✅ B42.13: stats:get(CharacterStat.WETNESS) / stats:set(CharacterStat.WETNESS, v)
-------------------------------------------------

local MODULE = "RPGSkillTree"
local _pcall = pcall
local lastWet = {}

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

-------------------------------------------------
-- 키 생성
-------------------------------------------------
local function getKey(player)
    local id = player and player.getOnlineID and player:getOnlineID()
    if id and id ~= -1 then return id end
    return tostring(player)
end

-------------------------------------------------
-- st.factors.wetGain
-- 1.0 = 변화 없음
-- 0.8 = 젖음 증가량 -20%
-------------------------------------------------
local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.wetGain
    if type(f) ~= "number" then return 1.0 end
    return f
end

-------------------------------------------------
-- 핵심 로직: 증가분만 factor 적용
-------------------------------------------------
-- Survivor PDA 1.0.4: a factor of 1 changes nothing: no engine reads every frame while no node sets one; the
-- baseline restarts once a node does.
local idle = setmetatable({}, { __mode = 'k' })
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end
    if getFactor(player) == 1.0 then idle[player] = true; return end
    if idle[player] then idle[player] = nil; lastWet[getKey(player)] = nil end

    local stats = player.getStats and player:getStats() or nil
    if not stats or not CharacterStat or not CharacterStat.WETNESS then return end

    local ok1, cur = _pcall(function()
        return stats:get(CharacterStat.WETNESS)
    end)
    if not ok1 or type(cur) ~= "number" then return end

    local key = getKey(player)
    if lastWet[key] == nil then
        lastWet[key] = cur
        return
    end

    local prev   = lastWet[key]
    local change = cur - prev

    local factor = getFactor(player)
    local newV   = cur

    -------------------------------------------------
    -- ✅ 증가분만 감소
    -------------------------------------------------
    if change > 0 and factor ~= 1.0 then
        newV = prev + (change * factor)
    end

    -- clamp (0~100)
    if newV < 0 then newV = 0 end
    if newV > 100 then newV = 100 end

    if newV ~= cur then   -- Survivor PDA v0.10.115: written only when it changes
    _pcall(function()
        stats:set(CharacterStat.WETNESS, newV)
    end)
    end

    lastWet[key] = newV
end

-------------------------------------------------
-- 스냅샷 리셋
-------------------------------------------------
local function resetPlayer(player)
    if not player then return end
    lastWet[getKey(player)] = nil
end

Events.OnCreatePlayer.Add(resetPlayer)
Events.OnPlayerDeath.Add(resetPlayer)

-------------------------------------------------
-- OnTick
-------------------------------------------------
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

require('PRPGE_Tick').Add(OnTick,5,'WetFactor')   -- Survivor PDA 1.0.7: every 5th tick
return true
