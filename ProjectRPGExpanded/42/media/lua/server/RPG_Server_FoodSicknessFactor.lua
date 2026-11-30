-------------------------------------------------
-- RPG_Server_FoodSicknessFactor.lua
-------------------------------------------------
local MODULE = "RPGSkillTree"
local _pcall = pcall
local lastFoodSickness = {}

local function getKey(player)
    local id = player and player.getOnlineID and player:getOnlineID()
    if id and id ~= -1 then return id end
    return tostring(player)
end

-- factors.foodSicknessGain : 1.0 = 변화없음, 0.8 = 증가량 20% 감소
local function getFactor(player)
    local md = player and player:getModData()
    local st = md and md[MODULE]
    local f  = st and st.factors and st.factors.foodSicknessGain
    if type(f) ~= "number" then return 1.0 end
    return f
end

-- Survivor PDA 1.0.4: a factor of 1 changes nothing: no engine reads every frame while no node sets one; the
-- baseline restarts once a node does.
local idle = setmetatable({}, { __mode = 'k' })
local function applyToPlayer(player)
    if not player or (player.isDead and player:isDead()) then return end
    if getFactor(player) == 1.0 then idle[player] = true; return end
    if idle[player] then idle[player] = nil; lastFoodSickness[getKey(player)] = nil end

    local body = player.getBodyDamage and player:getBodyDamage() or nil
    if not body then return end

    -- FoodSickness는 BodyDamage 경로가 정석
    local ok1, cur = _pcall(function()
        if body.getFoodSicknessLevel then
            return body:getFoodSicknessLevel()
        elseif body.getFoodSickness then
            return body:getFoodSickness()
        end
        return nil
    end)
    if not ok1 or cur == nil then return end

    local key = getKey(player)
    if lastFoodSickness[key] == nil then
        lastFoodSickness[key] = cur
        return
    end

    local prev = lastFoodSickness[key]
    local change = cur - prev

    local factor = getFactor(player)
    local newV = cur

    -- ✅ 증가분만 factor 적용
    if change > 0 then
        newV = prev + (change * factor)
    end

    -- clamp 0~100
    if newV < 0 then newV = 0 end
    if newV > 100 then newV = 100 end

    if newV ~= cur then   -- Survivor PDA v0.10.115: written only when it changes
    _pcall(function()
        if body.setFoodSicknessLevel then
            body:setFoodSicknessLevel(newV)
        elseif body.SetFoodSicknessLevel then
            body:SetFoodSicknessLevel(newV)
        elseif body.setFoodSickness then
            body:setFoodSickness(newV)
        end
    end)
    end

    lastFoodSickness[key] = newV
end

local function OnTick()
    local ops = not (isClient and isClient()) and getOnlinePlayers() or nil   -- Survivor PDA 1.0.9: a multiplayer client changes only its own survivor
    if ops then
        for i=0, ops:size()-1 do applyToPlayer(ops:get(i)) end
    else
        applyToPlayer(getPlayer())
    end
end

require('PRPGE_Tick').Add(OnTick,5,'FoodSicknessFactor')   -- Survivor PDA 1.0.7: every 5th tick
return true
