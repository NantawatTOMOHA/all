-- RPG Skill Tree v17: singleplayer vanilla-ammo passive drops.
-- Only count kills committed after the watcher has initialized. Avoid double-paying SP.
local Ammo = require 'RPG_Shared_AmmoDrops'
local tick = 0
local lastPlayer, lastKills = nil, nil
local function isSP()
    return type(isMultiplayer) == 'function' and not isMultiplayer()
end
local function give(player, fullType)
    local inv = player and player.getInventory and player:getInventory()
    if not inv then return false end
    local ok, item = pcall(function() return inv:AddItem(fullType) end)
    return ok and item ~= nil
end
local function poll()
    if not isSP() then return end
    tick = tick + 1
    if tick % 15 ~= 0 then return end
    local player = getPlayer and getPlayer()
    if not player or (player.isDead and player:isDead()) then return end
    if player ~= lastPlayer then
        lastPlayer, lastKills = player, nil
    end
    local ok, value = pcall(function() return player:getZombieKills() end)
    if not ok or type(value) ~= 'number' then return end
    local count = math.max(0, math.floor(value))
    if lastKills == nil or count < lastKills then
        lastKills = count
        return
    end
    local gained = count - lastKills
    if gained <= 0 then return end
    -- Preserve a backlog rather than dropping the 101st+ kill when a tick batch spikes.
    local process = math.min(gained, 100)
    lastKills = lastKills + process
    for i = 1, require('PRPGE_KillGuard').Seen(player, process, 'sp_ammo') do Ammo.roll(player, give) end   -- Survivor PDA 1.0.3: only deaths seen
end
if Events and Events.OnTick then require('PRPGE_Tick').Add(poll,1,'SPAmmoDrops') end
return true
