-- RPG Skill Tree B42.21: SP-only equipped-item effect bridge.
-- Never runs on MP. No item scripts, random-box rates or nodes are modified.
-- Read the actual worn inventory: B42 ItemBodyLocation keys are typed and
-- the old server helper relied on outdated/mismatched slot identifiers.
local MODULE = 'RPGSkillTree'
local INTERVAL = 7
local ticks = 0
local playerLast
local lastSignature
local waitingLogged = false

local Equipment=require 'PRPGE_Equipment'
local BONUSES=Equipment.BONUSES
local KEYS = {'xpMul','carryMul','hungerGainMul','thirstGainMul',
              'staminaDrainMul','painGainMul','boneDrop'}

local function isSP()
    return type(isMultiplayer) == 'function' and not isMultiplayer()
end

local getEquipped=Equipment.Types
local factorsFor=Equipment.Factors

local function matches(actual, expected)
    if type(actual) ~= 'table' then return false end
    for _,key in ipairs(KEYS) do
        local x,y = actual[key],expected[key]
        if type(y)=='number' then
            if type(x)~='number' or math.abs(x-y)>0.000001 then return false end
        elseif x~=y then return false end
    end
    return true
end

local function poll()
    if not isSP() then return end
    ticks = ticks + 1
    if ticks % INTERVAL ~= 0 then return end
    local player = getPlayer and getPlayer()
    if not player or (player.isDead and player:isDead()) then return end
    if player ~= playerLast then
        playerLast = player
        lastSignature = nil
        waitingLogged = false
    end
    local types = getEquipped(player)
    if not types then return end
    local signature = table.concat(types, '|')
    local md = player.getModData and player:getModData()
    local st = md and md[MODULE]
    if not st then return end
    local desired = factorsFor(types)
    if lastSignature == signature and matches(st.itemFactors, desired) then return end
    if type(RPG_SP_DispatchCommand) ~= 'function' then
        if not waitingLogged then
            print('[RPG Equipment][SP] waiting for local RPG command router')
            waitingLogged = true
        end
        return
    end

    -- Reuse existing CalculateAndStoreFactors through RequestSync; this
    -- incorporates equipment multipliers into ALL existing node passives.
    -- When removed, factors are recalculated from nodes, not divided (no drift).
    local old = st.itemFactors
    st.itemFactors = desired
    local ok, accepted = pcall(RPG_SP_DispatchCommand, player, 'RequestSync', {})
    if ok and accepted == true then
        lastSignature = signature
        print('[RPG Equipment][SP] equipped bonuses updated: ' ..
            (#types>0 and signature or 'none'))
    else
        st.itemFactors = old
        if not waitingLogged then
            print('[RPG Equipment][SP] refresh failed: ' .. tostring(accepted))
            waitingLogged = true
        end
    end
end

if Events and Events.OnTick then
    require('PRPGE_Tick').Add(poll,1,'SPItemEffects')
    print('[RPG Equipment][SP] equipped-item watcher registered')
end
return true
