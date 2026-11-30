-- Project RPG v45: Build 42 multiplayer Ammo Collector, server-authoritative.
-- Zombie death callbacks enqueue chance-rolled rewards; inventory is modified only
-- after the owning client confirms its inventory exists. Each batch is issued
-- using the same AddItems + sendAddItemsToContainer pair used in vanilla farming.
local Ammo = require 'RPG_Shared_AmmoDrops'
local MODULE = 'ProjectRPGAmmoSync'
local FLUSH_TICKS = 10       -- Coalesce simultaneous zombie deaths before networking.
local MAX_BATCH = 72        -- Keep packets small when dozens die at once.
local TIMEOUT_TICKS = 300   -- Retry prepare if the client hasn't acknowledged.
local states = setmetatable({}, { __mode = 'k' })
local tick = 0
local sequence = 0

local function isMP()
    return type(isMultiplayer) == 'function' and isMultiplayer()
end

local function alive(player)
    return player and (not player.isDead or not player:isDead())
end

local function stateFor(player)
    local s = states[player]
    if not s then
        s = { pending = {}, phase = 'idle', batch = 0, since = tick }
        states[player] = s
    end
    return s
end

-- Called only from SERVER OnZombieDead. Do not create inventory items here.
local function queueAmmo(player, fullType)
    if not alive(player) or type(fullType) ~= 'string' then return false end
    local s = stateFor(player)
    s.pending[fullType] = (s.pending[fullType] or 0) + 1
    return true
end

local function hasPending(s)
    for _, n in pairs(s.pending) do
        if n and n > 0 then return true end
    end
    return false
end

local function sendTo(player, command, args)
    if type(sendServerCommand) ~= 'function' then return false end
    local ok, err = pcall(sendServerCommand, player, MODULE, command, args)
    if not ok then
        print('[Project RPG Ammo][MP] ' .. tostring(command) .. ' command failed: ' .. tostring(err))
    end
    return ok
end

local function prepare(player, s)
    if not hasPending(s) or not alive(player) then return end
    if type(sendAddItemsToContainer) ~= 'function' then
        if not s.noBulkWarn then
            print('[Project RPG Ammo][MP] sendAddItemsToContainer not available; no unsynced ammo created')
            s.noBulkWarn = true
        end
        return
    end
    -- Pre-sync handshake: the client verifies that its inventory is ready
    -- before any server-side ammo item is created.
    sequence = sequence + 1
    s.batch = sequence
    s.phase = 'prepare'
    s.since = tick
    if not sendTo(player, 'Prepare', { batch = s.batch }) then s.phase = 'idle' end
end

local function bulkGrant(player, s)
    if not alive(player) then return end
    local inv = player.getInventory and player:getInventory()
    if not inv or type(sendAddItemsToContainer) ~= 'function' then return end
    local free = MAX_BATCH
    local ids = {}
    local total = 0
    -- Stable ordering prevents starvation of rarer ammunition types.
    local sorted={}
    for fullType in pairs(s.pending) do sorted[#sorted+1]=fullType end
    table.sort(sorted)
    for _,fullType in ipairs(sorted) do
        local queued = s.pending[fullType] or 0
        if queued > 0 and free > 0 then
            local amount = math.min(queued, free)
            local ok, items = pcall(function() return inv:AddItems(fullType, amount) end)
            if not ok or not items or not items.size then
                print('[Project RPG Ammo][MP] AddItems failed: ' .. tostring(fullType))
            else
                local okCount, created = pcall(function() return items:size() end)
                created = okCount and tonumber(created) or 0
                if created > 0 then
                    -- Configure server-created supply items BEFORE replication.
                    for i=0,created-1 do require('PRPGE_Supplies').Configure(items:get(i),fullType) end
                    -- Post-grant authoritative replication; send one batch per type.
                    local synced, err = pcall(sendAddItemsToContainer, inv, items)
                    if synced then
                        local actual = 0
                        for i = 0, created-1 do
                            local item = items:get(i)
                            if item then
                                actual = actual + 1
                                local okId, id = pcall(function() return item:getID() end)
                                if okId and id ~= nil then ids[#ids+1] = tonumber(id) end
                            end
                        end
                        s.pending[fullType] = math.max(0,queued-actual)
                        total = total + actual
                        free = free - actual
                    else
                        -- Abort inventory mutation when the post-add packet fails.
                        for i = 0, created-1 do
                            local item = items:get(i)
                            if item then pcall(function() inv:Remove(item) end) end
                        end
                        print('[Project RPG Ammo][MP] bulk sync failed: ' .. tostring(fullType) .. ' - ' .. tostring(err))
                    end
                end
            end
        end
    end
    s.phase = 'receipt'
    s.since = tick
    s.granted = total
    if not sendTo(player, 'Granted', { batch = s.batch, ids = ids, amount = total }) then
        -- No second inventory-add packet here: blindly retransmitting items
        -- may create duplicate/ghost entries when the first packet was delayed.
        print('[Project RPG Ammo][MP] post-grant ACK request failed; items already sent')
        s.phase = 'idle'
    end
end

local function onClientCommand(module, command, player, args)
    if module ~= MODULE or not isMP() or not alive(player) then return end
    if type(args) ~= 'table' or type(args.batch) ~= 'number' then return end
    local s = states[player]
    if not s or args.batch ~= s.batch then return end
    if command == 'Ready' and s.phase == 'prepare' then
        -- Client inventory acknowledged: create and broadcast after pre-sync.
        bulkGrant(player, s)
    elseif (command == 'Confirmed' or command == 'Missing') and s.phase == 'receipt' then
        if command == 'Missing' then
            print('[Project RPG Ammo][MP] client reports missing ammo after sync, batch=' .. tostring(s.batch) .. ' missing=' .. tostring(args.missing))
        end
        s.phase = 'idle'
        s.since = tick
    end
end

local function onZombieDead(zombie)
    if not isMP() or not zombie then return end
    local attacker = zombie.getAttackedBy and zombie:getAttackedBy() or nil
    if not attacker and zombie.getLastHitBy then attacker = zombie:getLastHitBy() end
    if not attacker or not instanceof(attacker, 'IsoPlayer') or not alive(attacker) then return end
    -- One roll per zombie death, regardless of how many zombies die that frame.
    if not require('PRPGE_KillGuard').First(zombie, 'ammo') then return end   -- Survivor PDA 1.0.3: one roll per real death
    Ammo.roll(attacker, queueAmmo)
end

local function onTick()
    if not isMP() then return end
    tick = tick + 1
    if tick % FLUSH_TICKS ~= 0 then return end
    for player,s in pairs(states) do
        if not alive(player) then
            states[player] = nil
        elseif s.phase == 'idle' then
            if hasPending(s) then prepare(player,s) end
        elseif s.phase == 'prepare' and tick-s.since >= TIMEOUT_TICKS then
            -- Recover from a lost pre-sync request without discarding earned ammo.
            s.phase = 'idle'
            prepare(player,s)
        elseif s.phase == 'receipt' and tick-s.since >= TIMEOUT_TICKS then
            -- Network delivery cannot be guaranteed by pcall; log and let future
            -- rewards proceed instead of resending potentially duplicated items.
            print('[Project RPG Ammo][MP] no post-sync confirmation for batch ' .. tostring(s.batch))
            s.phase = 'idle'
        end
    end
end

if Events then
    if Events.OnZombieDead then Events.OnZombieDead.Add(onZombieDead) end
    if Events.OnClientCommand then Events.OnClientCommand.Add(onClientCommand) end
    if Events.OnTick then require('PRPGE_Tick').Add(onTick,1,'ServerAmmoDrops') end
end
return {Queue=queueAmmo}
