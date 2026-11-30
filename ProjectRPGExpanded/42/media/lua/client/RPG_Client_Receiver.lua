local MODULE = "RPGSkillTree"
local CMD_REQUEST_SYNC = "RequestSync"
local CMD_PUSH_STATE   = "PushState"

RPG_ClientState = RPG_ClientState or { state = nil, ready = false }
local lastSequence=nil
local lastGeneEditSeq=nil
local Gene = require "RPG_Shared_GeneTraits"
local function applyGeneState(st)
    local pl = getSpecificPlayer(0) or getPlayer()
    if not pl or not pl.getCharacterTraits or type(st.geneEdits) ~= 'table' then return end
    for id,action in pairs(st.geneEdits) do
        if action == 'add' or action == 'remove' then
            local row = Gene.find(id,action,false)
            if row and Gene.has(pl,row.trait) ~= (action == 'add') then
                pcall(function()
                    if action == 'add' then pl:getCharacterTraits():add(row.trait)
                    else pl:getCharacterTraits():remove(row.trait) end
                end)
            end
        end
    end
end

-- Sending is not an acknowledgement: retry until authoritative state arrives.
local retryTicks = 0
require "RPG_Client_Commands"

local function isPlayerReady(pl)
    if not pl then return false end
    if isClient() and not isServer() then
        if pl.getOnlineID and pl:getOnlineID() == -1 then return false end
    end
    return true
end

local function requestSyncIfReady()
    if RPG_ClientState.ready then return end
    local pl = getSpecificPlayer(0) or getPlayer()
    if not isPlayerReady(pl) then return end
    if retryTicks > 0 then
        retryTicks = retryTicks - 1
        return
    end
    if RPG_ClientCommands and RPG_ClientCommands.RequestSync then
        retryTicks = 180
        RPG_ClientCommands.RequestSync()
    end
end

-- 서버 → 클라
local function OnServerCommand(module, command, args)
    if module ~= MODULE then return end
    args = args or {}
    if command == CMD_PUSH_STATE and type(args.state) == "table" then
        local seq=tonumber(args.state.rpgSyncSeq)
        -- Survivor PDA 1.0.5: 3 or more below the last one = the server's counter went back (an older save): take it
        if seq and lastSequence and seq<=lastSequence and lastSequence-seq<3 then return end
        if seq then lastSequence=seq end
        RPG_ClientState.state = args.state
        RPG_ClientState.ready = true
        local geneSeq = tonumber(args.state.geneEditSeq) or 0
        if lastGeneEditSeq ~= geneSeq then
            applyGeneState(args.state)
            lastGeneEditSeq=geneSeq
        end
    end
end
Events.OnServerCommand.Add(OnServerCommand)

-- “안전한 순간”들에만 시도
Events.OnCreatePlayer.Add(function()
    RPG_ClientState.ready = false
    RPG_ClientState.state = nil
    lastSequence = nil
    lastGeneEditSeq = nil
    retryTicks = 0
    requestSyncIfReady()
end)

Events.OnGameStart.Add(function()
    requestSyncIfReady()
end)

-- Initial requests stop after a state response; normal server pushes continue.
require('PRPGE_Tick').Add(function()
    requestSyncIfReady()
end)

return true
