-------------------------------------------------
-- RPG_Server_StressFactor.lua
-- SERVER ONLY: apply st.factors.stressGain to CharacterStat.STRESS
-- 방식: "증가분만" factor 적용 (ThirstFactor/HungerFactor 동일 패턴)
-------------------------------------------------

local MODULE = "RPGSkillTree"
local _pcall = pcall
local lastStress = {}

local function getKey(player)
    local id = player and player.getOnlineID and player:getOnlineID()
    if id and id ~= -1 then return id end
    return tostring(player)
end

local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.stressGain
    if type(f) ~= "number" then return 1.0 end
    return f
end

local function clampStress(v)
    if v == nil then return nil end
    -- PZ에서 STRESS는 보통 0~1(실수)인데, 혹시 0~100로 들어오는 경우도 방어
    if v > 1.0 then
        if v < 0 then v = 0 end
        if v > 100 then v = 100 end
        return v
    else
        if v < 0 then v = 0 end
        if v > 1 then v = 1 end
        return v
    end
end

-- Survivor PDA 1.0.4: a factor of 1 changes nothing: no engine reads every frame while no node sets one; the
-- baseline restarts once a node does.
local idle = setmetatable({}, { __mode = 'k' })
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end
    if getFactor(player) == 1.0 then idle[player] = true; return end
    if idle[player] then idle[player] = nil; lastStress[getKey(player)] = nil end
    local stats = player.getStats and player:getStats() or nil
    if not stats then return end

    local ok1, cur = _pcall(function()
        return stats:get(CharacterStat.STRESS)
    end)
    if not ok1 or cur == nil then return end

    local key = getKey(player)
    if lastStress[key] == nil then
        lastStress[key] = cur
        return
    end

    local prev = lastStress[key]
    local change = cur - prev

    local factor = getFactor(player)
    local newStress = cur

    -- 증가분만 factor 적용 (감소분은 그대로 둠)
    if change > 0 then
        newStress = prev + (change * factor)
    end

    newStress = clampStress(newStress)
    if newStress == nil then return end

    if newStress ~= cur then   -- Survivor PDA v0.10.115: written only when it changes
    _pcall(function()
        stats:set(CharacterStat.STRESS, newStress)
    end)
    end

    lastStress[key] = newStress
end

local function OnTick()
    local ops = not (isClient and isClient()) and getOnlinePlayers() or nil   -- Survivor PDA 1.0.9: a multiplayer client changes only its own survivor
    if ops then
        for i = 0, ops:size()-1 do
            applyToPlayer(ops:get(i))
        end
    else
        applyToPlayer(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,5,'StressFactor')   -- Survivor PDA 1.0.7: every 5th tick

return true
