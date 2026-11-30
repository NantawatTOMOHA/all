-------------------------------------------------
-- RPG_Server_PanicFactor.lua
-------------------------------------------------
local MODULE = "RPGSkillTree"
local _pcall = pcall
local lastPanic = {}

local function getKey(player)
    local id = player and player.getOnlineID and player:getOnlineID()
    if id and id ~= -1 then return id end
    return tostring(player)
end

-- st.factors.panicGain:
-- 1.0 = 변화 없음
-- 0.8 = 공황 증가량 80%만 반영(20% 감소)
local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.panicGain
    if type(f) ~= "number" then return 1.0 end
    return f
end

-- Survivor PDA 1.0.4: a factor of 1 changes nothing: no engine reads every frame while no node sets one; the
-- baseline restarts once a node does.
local idle = setmetatable({}, { __mode = 'k' })
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end
    if getFactor(player) == 1.0 then idle[player] = true; return end
    if idle[player] then idle[player] = nil; lastPanic[getKey(player)] = nil end
    local stats = player.getStats and player:getStats() or nil
    if not stats then return end
    if not (CharacterStat and CharacterStat.PANIC) then return end

    local ok1, cur = _pcall(function()
        return stats:get(CharacterStat.PANIC)
    end)
    if not ok1 or cur == nil then return end

    local key = getKey(player)
    if lastPanic[key] == nil then
        lastPanic[key] = cur
        return
    end

    local prev = lastPanic[key]
    local change = cur - prev

    local factor = getFactor(player)
    local newPanic = cur

    -- ✅ 증가분만 factor 적용 (감소분은 그대로 둠)
    if change > 0 then
        newPanic = prev + (change * factor)
    end

    -- ✅ Panic은 0~100
    if newPanic < 0 then newPanic = 0 end
    if newPanic > 100 then newPanic = 100 end

    _pcall(function()
        stats:set(CharacterStat.PANIC, newPanic)
    end)

    lastPanic[key] = newPanic
end

local function OnTick()
    local ops = not (isClient and isClient()) and getOnlinePlayers() or nil   -- Survivor PDA 1.0.9: a multiplayer client changes only its own survivor
    if ops then
        for i=0, ops:size()-1 do
            applyToPlayer(ops:get(i))
        end
    else
        applyToPlayer(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,5,'PanicFactor')   -- Survivor PDA 1.0.7: every 5th tick
return true
