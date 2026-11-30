------------------------------------------------------------
-- RPG_Client_SP_NeedsWeight.lua - B42.21 needs/carry fix
-- SP client-side ONLY. XP, skill purchase and MP authority untouched.
-- B42's frame OnTick lives on the client. Server-only OnTick did
-- not consistently run for SP, so earlier st.factors were stored
-- but HUNGER, THIRST and maximum carry weight never applied.
------------------------------------------------------------
local MODULE = 'RPGSkillTree'
local TICK_INTERVAL = 10
local ticks = 0
local lastPlayer = nil
local lastValues = {}
local carry = {}
local announced = false

local function isSP()
    return type(isMultiplayer) == 'function' and not isMultiplayer()
end

local function round(n)
    return math.floor(n)
end

local function clamp(n, lo, hi)
    return math.max(lo, math.min(hi, n))
end

local function safeCall(fn)
    local ok, res = pcall(fn)
    if ok then return res end
    return nil
end

local function readFactors(player)
    local md = player:getModData()
    local st = md and md[MODULE]
    if st and type(st.factors) == 'table' then return st.factors, md end
    -- SP UI sync fallback while saved ModData is initializing.
    local uiSt = RPG_ClientState and RPG_ClientState.state
    return (uiSt and type(uiSt.factors) == 'table') and uiSt.factors or nil, md
end

-- Delta correction changes ONLY naturally rising hunger/thirst.
-- Drinking/eating (negative delta) stays untouched; never reduce
-- a stat repeatedly without observing an actual increase.
local function applyNeed(player, statEnum, factor, name)
    if not (statEnum and player and player.getStats) then return end
    local stats = player:getStats()
    if not stats then return end
    local now = safeCall(function() return stats:get(statEnum) end)
    if type(now) ~= 'number' then return end
    local previous = lastValues[name]
    if previous == nil then
        lastValues[name] = now
        return
    end
    local nextValue = now
    if now > previous and factor ~= 1 then
        local minVal = safeCall(function() return statEnum:getMinimumValue() end) or 0
        local maxVal = safeCall(function() return statEnum:getMaximumValue() end) or 1
        nextValue = clamp(previous + (now - previous) * factor, minVal, maxVal)
        if math.abs(nextValue - now) > 0.0000001 then
            local ok, err = pcall(function() stats:set(statEnum, nextValue) end)
            if not ok then
                if not lastValues[name .. 'Error'] then
                    print('[RPG Needs][SP] ERROR ' .. name .. ': ' .. tostring(err))
                    lastValues[name .. 'Error'] = true
                end
                nextValue = now
            end
        end
    end
    lastValues[name] = nextValue
end

-- B42.21 Java signatures are int: setMaxWeightBase(int), setMaxWeight(int).
-- Keep an unbuffed baseline to prevent compounding on every tick.
-- The underlying player inventory has an independent hard capacity,
-- which is deliberately not altered by this passive.
local function applyCarry(player, factor, md)
    if not md or not player.getMaxWeightBase or not player.setMaxWeightBase then return end
    local currentBase = safeCall(function() return player:getMaxWeightBase() end)
    if type(currentBase) ~= 'number' then return end

    -- No purchased carry node: never override vanilla strength/injury
    -- recalculation. Restore only once on losing an active modifier.
    if math.abs(factor - 1) < 0.000001 then
        if carry.active then
            if carry.base and currentBase ~= carry.base then
                pcall(function() player:setMaxWeightBase(carry.base) end)
            end
            md.RPG_BaseMaxWeight = nil
            md.RPG_BaseEffectiveMaxWeight = nil
            carry = {}
        end
        return
    end

    if not carry.base then
        carry.base = tonumber(md.RPG_BaseMaxWeight) or currentBase
        carry.base = clamp(round(carry.base), 1, 100)
        md.RPG_BaseMaxWeight = carry.base
        local displayed = safeCall(function() return player:getMaxWeight() end)
        if type(displayed) == 'number' then
            local savedEffective = tonumber(md.RPG_BaseEffectiveMaxWeight)
            if savedEffective and savedEffective > 0 then
                carry.displayBase = round(savedEffective)
            elseif currentBase ~= carry.base and currentBase > 0 then
                -- Migration from v7: undo any already persisted multiplier.
                carry.displayBase = round(displayed * carry.base / currentBase)
            else
                carry.displayBase = round(displayed)
            end
            md.RPG_BaseEffectiveMaxWeight = carry.displayBase
        end
    elseif carry.lastBase ~= nil and currentBase ~= carry.lastBase then
        -- A vanilla refresh or another mod changed the unbuffed base.
        -- Rebase instead of multiplying a previously buffed value.
        carry.base = clamp(round(currentBase), 1, 100)
        md.RPG_BaseMaxWeight = carry.base
        carry.lastBase = nil
        carry.displayBase = nil
    end

    local targetBase = clamp(round(carry.base * factor), 1, 100)
    if currentBase ~= targetBase then
        local ok, err = pcall(function() player:setMaxWeightBase(targetBase) end)
        if not ok then
            if not carry.error then
                print('[RPG Needs][SP] ERROR setMaxWeightBase: ' .. tostring(err))
                carry.error = true
            end
            return
        end
    end
    carry.lastBase = targetBase
    carry.active = true

    if not announced then
        print(string.format('[RPG Needs][SP] carry base=%d effective=%d multiplier=%.3f',
            carry.base, targetBase, factor))
        announced = true
    end
end

local function poll()
    if not isSP() then return end
    ticks = ticks + 1
    if ticks % TICK_INTERVAL ~= 0 then return end
    local player = getPlayer and getPlayer() or nil
    if not player or (player.isDead and player:isDead()) then return end
    if player ~= lastPlayer then
        lastPlayer = player
        lastValues = {}
        carry = {}
        announced = false
    end
    local factors, md = readFactors(player)
    if not factors then return end
    local h = clamp(tonumber(factors.hungerGain) or 1, 0.05, 5)
    local t = clamp(tonumber(factors.thirstGain) or 1, 0.05, 5)
    local w = clamp(tonumber(factors.carryWeightMul) or 1, 0.1, 10)
    if CharacterStat then
        applyNeed(player, CharacterStat.HUNGER, h, 'hunger')
        applyNeed(player, CharacterStat.THIRST, t, 'thirst')
    end
    -- PRPGE v0.10.71: carry weight is applied by PRPGE_CarryWeight (every update, SP and MP).
    local _ = w
end

if Events and Events.OnTick then
    require('PRPGE_Tick').Add(poll,1,'SPNeedsWeight')
    print('[RPG Needs][SP] B42.21 hunger/thirst/carry watcher registered')
end
return true
