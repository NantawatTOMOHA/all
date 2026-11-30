-- RPG Skill Tree B42.21: single-player stat/physical-skill passive bridge.
-- SP only; preserves existing v8.2 hunger, thirst, carry & zombie XP paths.
-- No client mutation on multiplayer; MP stat paths live on the server.
local MODULE = 'RPGSkillTree'
local Keystone=require 'RPG_Shared_EnduranceKeystone'
local INTERVAL = 10
local counter = 0
local currentPlayer
local last = {}
local lastHour
local inBonusXP = false
local warned = {}
local applyBookMultipliers

local function isSP()
    return type(isMultiplayer) == 'function' and not isMultiplayer()
end
local function safe(fn)
    local ok, value = pcall(fn)
    if ok then return value end
end
local function factorsOf(player)
    local md = player and player.getModData and player:getModData()
    local st = md and md[MODULE]
    if st and type(st.factors) == 'table' then return st.factors end
    local uiSt = RPG_ClientState and RPG_ClientState.state
    return uiSt and uiSt.factors or nil
end
local function clamp(n, lo, hi)
    if lo and n < lo then return lo end
    if hi and n > hi then return hi end
    return n
end
local function readStat(player, key)
    if not (CharacterStat and CharacterStat[key]) then return nil end
    local stats = player and player.getStats and player:getStats()
    if not stats then return nil end
    local enum = CharacterStat[key]
    local value = safe(function() return stats:get(enum) end)
    if type(value) ~= 'number' then return nil end
    return value, stats, enum
end
local function delta(player, key, multiplier, direction)
    local val, stats, enum = readStat(player, key)
    if val == nil then return end
    local previous = last[key]
    if previous == nil then last[key] = val; return end
    local difference = val - previous
    if type(multiplier) ~= 'number' or multiplier == 1 or
       (direction == 'up' and difference <= 0) or
       (direction == 'down' and difference >= 0) or difference == 0 then
        last[key] = val
        return
    end
    local low = safe(function() return enum:getMinimumValue() end)
    local high = safe(function() return enum:getMaximumValue() end)
    -- The old 0..100 hard-code is not valid for every B42 CharacterStat.
    local adjusted = clamp(previous + difference * multiplier,
        type(low) == 'number' and low or nil, type(high) == 'number' and high or nil)
    local ok, err = pcall(function() stats:set(enum, adjusted) end)
    if ok then last[key] = adjusted
    else
        last[key] = val
        if not warned[key] then
            print('[RPG Passive][SP] WARN ' .. key .. ': ' .. tostring(err))
            warned[key] = true
        end
    end
end
local function worldHours()
    return safe(function() return getGameTime():getWorldAgeHours() end)
end
local function recoverStat(player, key, rate, passedHours)
    local cur, stats, enum = readStat(player, key)
    if cur == nil or cur <= 0 or rate <= 1 or not passedHours or passedHours <= 0 then return end
    local low = safe(function() return enum:getMinimumValue() end)
    local high = safe(function() return enum:getMaximumValue() end)
    local adjusted = clamp(cur - (rate - 1) * 100 * passedHours,
        type(low) == 'number' and low or 0, type(high) == 'number' and high or nil)
    safe(function() stats:set(enum, adjusted) end)
end
local function poll()
    if not isSP() then return end
    counter = counter + 1
    if counter % INTERVAL ~= 0 then return end
    local player = getPlayer and getPlayer()
    if not player or (player.isDead and player:isDead()) then return end
    if player ~= currentPlayer then
        currentPlayer = player
        last = {}
        lastHour = nil
        warned = {}
    end
    local f = factorsOf(player)
    if not f then return end
    applyBookMultipliers(player, f)
    -- Hunger/thirst/carry are exclusively handled in RPG_Client_SP_NeedsWeight.
    delta(player, 'STRESS', tonumber(f.stressGain) or 1, 'up')
    delta(player, 'PANIC', tonumber(f.panicGain) or 1, 'up')
    delta(player, 'WETNESS', tonumber(f.wetGain) or 1, 'up')
    delta(player, 'FOOD_SICKNESS', tonumber(f.foodSicknessGain) or 1, 'up')
    delta(player, 'PAIN', tonumber(f.painGain) or 1, 'up')
    local regen = tonumber(f.staminaRegen) or 1
    local drain = tonumber(f.staminaDrain) or 1
    local endurance = readStat(player, 'ENDURANCE')
    local md=player:getModData()
    local st=md and md[MODULE] or (RPG_ClientState and RPG_ClientState.state)
    if st and Keystone.active(st.nodes) then
        last.ENDURANCE=nil -- selected final node has exactly one local watcher
    elseif endurance ~= nil then
        local prev = last.ENDURANCE
        if prev ~= nil then
            if endurance > prev then delta(player, 'ENDURANCE', regen, 'up')
            elseif endurance < prev then delta(player, 'ENDURANCE', drain, 'down')
            else last.ENDURANCE = endurance end
        else last.ENDURANCE = endurance end
    end
    -- Recovery passives must act on elapsed game-time, not "each 10 frames"
    -- (the latter would drain a 100-point moodle almost instantaneously).
    local hour = worldHours()
    if type(hour) == 'number' then
        if lastHour ~= nil then
            local dt = clamp(hour - lastHour, 0, 0.05) -- cap abrupt time jumps
            recoverStat(player, 'BOREDOM', tonumber(f.boredomRecovery) or 1, dt)
            recoverStat(player, 'UNHAPPINESS', tonumber(f.unhappyRecovery) or 1, dt)
        end
        lastHour = hour
    end
end

-- B42.21: restore the original skill-book XP multiplier API in singleplayer.
-- All XP calculation stays inside the game (no AddXP event / no bonus XP grants).
-- The four physical skills contribute +1 per small node and +6 per big node;
-- base 1x is retained, so the first +1 node gives 2x in total.
local xpBookSpecs = {
    {field='strengthXP', name='Strength'},
    {field='fitnessXP', name='Fitness'},
    {field='nimbleXP', name='Nimble'},
    {field='runningXP', name='Sprinting', fallback='Running'},
}
local lastBooks = setmetatable({}, {__mode='k'})
applyBookMultipliers = function(player, factors)
    if not player or not factors then return end
    local xp = safe(function() return player:getXp() end)
    if not xp or not xp.addXpMultiplier then return end
    local map = safe(function() return xp:getMultiplierMap() end)
    if not map then return end
    local state = lastBooks[player]
    if not state then
        state = {}
        lastBooks[player] = state
    end
    for _, spec in ipairs(xpBookSpecs) do
        local perk = Perks and (Perks[spec.name] or (spec.fallback and Perks[spec.fallback]))
        if perk then
            local points = tonumber(factors[spec.field]) or 0
            points = math.max(0, math.min(10, points))
            local desired = (points > 0) and math.min(10, 1 + points) or nil
            local remembered = state[spec.field]
            local current = safe(function() return map:get(perk) end)

            -- Book multipliers are per-perk entries; only modify our four perks.
            -- Do not delete an existing book/other-mod multiplier when no node is active.
            if remembered then
                if not desired then
                    if current == remembered.entry then
                        safe(function()
                            map:remove(perk)
                            if remembered.previous ~= nil then map:put(perk, remembered.previous) end
                        end)
                    end
                    state[spec.field] = nil
                elseif remembered.value ~= desired or current == nil then
                    local ok, err = pcall(function()
                        map:remove(perk)
                        xp:addXpMultiplier(perk, desired, 0, 10)
                    end)
                    if ok then
                        remembered.value = desired
                        remembered.entry = safe(function() return map:get(perk) end)
                    elseif not warned['book_'..spec.field] then
                        warned['book_'..spec.field] = true
                        print('[RPG PerkXP][SP] ERROR ' .. spec.field .. ': ' .. tostring(err))
                    end
                end
            elseif desired then
                local ok, err = pcall(function()
                    xp:addXpMultiplier(perk, desired, 0, 10)
                end)
                if ok then
                    state[spec.field] = {
                        value=desired,
                        previous=current,
                        entry=safe(function() return map:get(perk) end),
                    }
                    print('[RPG PerkXP][SP] book multiplier ' .. spec.field .. ' x' .. tostring(desired))
                elseif not warned['book_'..spec.field] then
                    warned['book_'..spec.field] = true
                    print('[RPG PerkXP][SP] ERROR ' .. spec.field .. ': ' .. tostring(err))
                end
            end
        end
    end
end
if Events and Events.OnTick then
    require('PRPGE_Tick').Add(poll,1,'SPPassives')
    print('[RPG Passive][SP] B42.21 stat watcher registered')
end
return true
