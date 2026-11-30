-------------------------------------------------
-- RPG_Server_BoredomRecoveryFactor.lua
-- SERVER ONLY
--
-- 목표:
--  - 지루함(Boredom)이 0이 아니면
--    증가 중 / 감소 중 상관없이 항상 0 쪽으로 끌어당김
--  - factor가 클수록 더 빠르게 0으로 수렴
--
-- boredom 범위: 0 ~ 100
-------------------------------------------------

local MODULE = "RPGSkillTree"
local _pcall = pcall
local lastBoredom = {}

-------------------------------------------------
-- player key
-------------------------------------------------
local function getKey(player)
    local id = player and player.getOnlineID and player:getOnlineID()
    if id and id ~= -1 then return id end
    return tostring(player)
end

-------------------------------------------------
-- boredom recovery factor
-- 1.0 = 변화 없음
-- 1.3 = 매 틱마다 현재 boredom의 30% 추가 감소
-- 2.0 = 매 틱마다 현재 boredom의 100% 감소 (즉시 0)
-------------------------------------------------
local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.boredomRecovery
    if type(f) ~= "number" or f <= 1.0 then return 1.0 end
    return f
end

-------------------------------------------------
-- clamp
-------------------------------------------------
local function clamp0_100(v)
    if v < 0 then return 0 end
    if v > 100 then return 100 end
    return v
end

-------------------------------------------------
-- boredom getter / setter
-------------------------------------------------
local function getBoredom(player)
    local body = player:getBodyDamage()
    if body and body.getBoredomLevel then
        return body:getBoredomLevel(), body
    end
    return nil, nil
end

local function setBoredom(body, v)
    v = clamp0_100(v)
    _pcall(function()
        if body.setBoredomLevel then
            body:setBoredomLevel(v)
        elseif body.SetBoredomLevel then
            body:SetBoredomLevel(v)
        end
    end)
end

-------------------------------------------------
-- 핵심 로직
-------------------------------------------------
-- Survivor PDA 1.0.4: a factor of 1 changes nothing: no engine reads every frame while no node sets one; the
-- baseline restarts once a node does.
local idle = setmetatable({}, { __mode = 'k' })
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end
    if getFactor(player) == 1.0 then idle[player] = true; return end
    if idle[player] then idle[player] = nil; lastBoredom[getKey(player)] = nil end

    local cur, body = getBoredom(player)
    if cur == nil or body == nil then return end

    local key = getKey(player)
    lastBoredom[key] = cur

    if cur <= 0 then return end

    local factor = getFactor(player)
    if factor <= 1.0 then return end

    -------------------------------------------------
    -- 🔥 핵심:
    -- 현재 값 자체를 기준으로 "0 쪽으로 당김"
    -------------------------------------------------
    local pullRate = (factor - 1.0)        -- 예: 1.3 → 0.3
    local pull     = cur * pullRate * 0.05 -- 5% 튜닝 계수 (안정성)

    local newV = cur - pull
    if newV < 0 then newV = 0 end

    if newV ~= cur then setBoredom(body, newV) end   -- Survivor PDA v0.10.115: written only when it changes
    lastBoredom[key] = newV
end

-------------------------------------------------
-- OnTick
-------------------------------------------------
local function OnTick()
    local ops = not (isClient and isClient()) and getOnlinePlayers() or nil   -- Survivor PDA 1.0.9: a multiplayer client changes only its own survivor
    if ops then
        for i = 0, ops:size() - 1 do
            applyToPlayer(ops:get(i))
        end
    else
        applyToPlayer(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,5,'BoredomFactor')   -- Survivor PDA 1.0.7: every 5th tick (it scales the change since its last look)
return true
