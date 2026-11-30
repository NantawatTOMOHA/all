-- Project RPG v45: client-side pre/post inventory synchronisation checks.
-- This file does not create or delete inventory items in multiplayer.
local MODULE = 'ProjectRPGAmmoSync'
local checks = {}
local prepares = {}
local tick = 0
local CHECK_INTERVAL = 10
local MAX_WAIT = 480 -- allow time for the authoritative inventory-add packet

local function isMPClient()
    return type(isClient) == 'function' and isClient()
end

local function localPlayer()
    local p = getPlayer and getPlayer()
    if not p or (p.isDead and p:isDead()) then return nil end
    return p
end

local function reply(player, command, data)
    if not player or type(sendClientCommand) ~= 'function' then return false end
    local ok, err = pcall(sendClientCommand, player, MODULE, command, data)
    if not ok then
        print('[Project RPG Ammo][Client] ' .. tostring(command) .. ' failed: ' .. tostring(err))
    end
    return ok
end

local function requestInventorySync(inv, stage)
    -- B42 ItemContainer method: ask the engine to reconcile this container.
    -- This never creates any client-side item or replays an item-add packet.
    if inv and inv.requestSync then
        local ok, err = pcall(function() inv:requestSync() end)
        if not ok then
            print('[Project RPG Ammo][Client] ' .. stage .. ' requestSync failed: ' .. tostring(err))
        end
    end
end

local function refreshUI()
    -- UI refresh is not inventory-authoritative sync. The server sends items.
    if ISInventoryPage and ISInventoryPage.dirtyUI then
        pcall(ISInventoryPage.dirtyUI)
    end
end

local function onServerCommand(module, command, args)
    if module ~= MODULE or not isMPClient() or type(args) ~= 'table' then return end
    local player = localPlayer()
    if not player then return end
    local inv = player.getInventory and player:getInventory()
    if not inv or type(args.batch) ~= 'number' then return end
    if command == 'Prepare' then
        -- Pre-grant: wait for a valid client inventory before acknowledging.
        -- Duplicate prepares are harmless; server matches batch + phase.
        refreshUI()
        requestInventorySync(inv, 'pre-grant')
        -- Allow the sync request one game tick before confirming readiness.
        prepares[args.batch] = { elapsed = 0 }
    elseif command == 'Granted' then
        if type(args.ids) ~= 'table' then return end
        checks[args.batch] = { ids = args.ids, elapsed = 0 }
        refreshUI()
    end
end

local function onTick()
    if not isMPClient() then return end
    tick = tick + 1
    if tick % CHECK_INTERVAL ~= 0 then return end
    require('PRPGE_ActionSupport').FlushBandages()
    local player = localPlayer()
    if not player then return end
    local inv = player.getInventory and player:getInventory()
    if not inv or not inv.getItemWithID then return end
    for batch, prep in pairs(prepares) do
        prep.elapsed = prep.elapsed + CHECK_INTERVAL
        if prep.elapsed >= CHECK_INTERVAL then
            reply(player, 'Ready', { batch = batch })
            prepares[batch] = nil
        end
    end
    for batch, check in pairs(checks) do
        local missing = 0
        for _, id in ipairs(check.ids) do
            local ok, item = pcall(function() return inv:getItemWithID(id) end)
            if not ok or not item then missing = missing + 1 end
        end
        if missing == 0 then
            requestInventorySync(inv, 'post-grant')
            refreshUI()
            reply(player,'Confirmed',{batch=batch})
            checks[batch] = nil
        else
            check.elapsed = check.elapsed + CHECK_INTERVAL
            if check.elapsed >= 120 and not check.resyncRequested then
                -- If the bulk packet has not arrived, ask the engine to resync
                -- the player inventory once. Do not create duplicate items.
                check.resyncRequested = true
                requestInventorySync(inv, 'post-grant-retry')
            end
            if check.elapsed >= MAX_WAIT then
                -- Never silently create ghost ammo on the client or resend an
                -- item-add packet without knowing if the original is delayed.
                reply(player,'Missing',{batch=batch,missing=missing})
                print('[Project RPG Ammo][Client] missing ' .. tostring(missing) .. ' server-authoritative ammo item(s), batch=' .. tostring(batch))
                checks[batch] = nil
            end
        end
    end
end

if Events then
    if Events.OnServerCommand then Events.OnServerCommand.Add(onServerCommand) end
    if Events.OnTick then require('PRPGE_Tick').Add(onTick,1,'MPAmmoSync') end
end
return true
