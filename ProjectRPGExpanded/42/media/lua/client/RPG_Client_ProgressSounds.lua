-- RPG Skill Tree v30: locally play progression cues only on authoritative state changes.
-- A starting/loaded PushState establishes a silent baseline. SP and MP both
-- deliver subsequent PushState through OnServerCommand.
local MODULE = 'RPGSkillTree'
local known = false
local lastLevel = 1
local lastSpent = 0
local lastSeq = nil
local announcedMax = 1
-- PRPGE v0.10.52: unlock sound by the rank of the node just acquired.
local lastNodes = nil
local RANK = { Normal = 1, Proficiency = 2, Mastery = 3, HybridMastery = 4, Prestige = 5 }
local function nodeTier(id)
    id = tostring(id)
    local ok, A = pcall(require, 'PRPGE_AscensionCore')
    local def = ok and type(A) == 'table' and A.DEFS and A.DEFS[id]
    if id:find('^PRPGE_PP_') or (def and def.kind == 'prestige') then return 'Prestige' end
    if id:find('^PRPGE_%u%u_HY_06$') then return 'HybridMastery' end
    if id:find('^PRPGE_%u%u_12$') then return 'Mastery' end
    if id:find('^PRPGE_%u%u_06$') or id:find('^PRPGE_%u%u_HY_01$') then return 'Proficiency' end
    return 'Normal'
end
RPG_ProgressNodeTier = nodeTier

local ModAudio = require 'RPG_Client_ModAudio'
local function play(name)
    return ModAudio.play(name)
end

local function receive(module, command, args)
    if module ~= MODULE or command ~= 'PushState' then return end
    local st = args and args.state
    if type(st) ~= 'table' then return end
    local seq = tonumber(st.rpgSyncSeq)
    if seq and lastSeq and seq <= lastSeq then return end
    if seq then lastSeq = seq end
    local level = tonumber(st.level) or 1
    local spent = tonumber(st.spentPoints) or 0
    spent = spent + (tonumber(st.geneSpentPoints) or 0)
    local nodes = type(st.nodes) == 'table' and st.nodes or {}
    if known then
        local best, bestRank = nil, 0
        if lastNodes then
            for id, on in pairs(nodes) do
                if on == true and not lastNodes[id] then
                    local tier = nodeTier(id)
                    if RANK[tier] > bestRank then best, bestRank = tier, RANK[tier] end
                end
            end
        end
        if best then
            if not play('PRPGE_Node_' .. best) then play('RPG_SkillUnlock') end
        elseif spent > lastSpent then play('RPG_SkillUnlock') end
        if level > lastLevel then
            play('RPG_LevelUp')
            if level > announcedMax then
                local player = (getPlayer and getPlayer()) or nil
                if player and player.Say then
                    player:Say(require('PRPGE_SayText').T('Level up! Now level '..tostring(level)..'! Open the skill tree with your assigned key.'))
                end
            end
        end
    end
    if level > announcedMax or not known then announcedMax = level end
    lastLevel = level
    lastSpent = spent
    lastNodes = {}
    for id, on in pairs(nodes) do if on == true then lastNodes[id] = true end end
    known = true
end

if Events and Events.OnServerCommand and Events.OnServerCommand.Add then
    Events.OnServerCommand.Add(receive)
end
if Events and Events.OnCreatePlayer and Events.OnCreatePlayer.Add then
    Events.OnCreatePlayer.Add(function()
        known = false
        lastSeq = nil
        lastNodes = nil
        announcedMax = 1
    end)
end
return true
