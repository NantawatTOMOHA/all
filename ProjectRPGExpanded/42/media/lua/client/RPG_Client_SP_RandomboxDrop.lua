-- RPG Skill Tree B42.21: SP-only random-box drop watcher.
-- Matches the existing SP XP / collector strategy, using the native kill count.
-- No changes to RPG XP, Memory Stones, Ritual Scrolls, or MP drop flow.
local Chance = require('RPG_Shared_RandomboxChance')
local Catalog = require('RPG_Shared_BoxCatalog')
local BOX_TYPE = 'RPGSkillTree.Randombox_Normal'
local ticks = 0
local lastPlayer
local lastKills
local function isSP()
    return type(isMultiplayer) == 'function' and not isMultiplayer()
end

local function award(player)
    local tier = Catalog.rollDrop(nil,player)
    if not tier then return end
    local inv = player and player.getInventory and player:getInventory()
    if not inv then return end
    local ok, item = pcall(function() return inv:AddItem(BOX_TYPE) end)
    if ok and item then
        Catalog.markItem(item,tier)
        print('[RPG Randombox][SP] drop=' .. tostring(tier))
        pcall(function() player:Say(getText('UI_RPG_Randombox_Lucky')) end)
    end
end

local function poll()
    if not isSP() then return end
    ticks = ticks + 1
    if ticks % 15 ~= 0 then return end
    local player = getPlayer and getPlayer()
    if not player or (player.isDead and player:isDead()) then return end
    if player ~= lastPlayer then
        lastPlayer = player
        lastKills = nil
    end
    if not player.getZombieKills then return end
    local ok, count = pcall(function() return player:getZombieKills() end)
    if not ok or type(count) ~= 'number' then return end
    count = math.max(0, math.floor(count))
    if lastKills == nil or count < lastKills then
        lastKills = count
        return
    end
    local gained = count - lastKills
    if gained <= 0 then return end
    lastKills = count
    for i = 1, require('PRPGE_KillGuard').Seen(player, math.min(100, gained), 'sp_box') do award(player) end   -- Survivor PDA 1.0.3: only deaths seen
end
if Events and Events.OnTick then
    require('PRPGE_Tick').Add(poll,1,'SPRandomboxDrop')
    print('[RPG Randombox][SP] drop watcher registered')
end
return true
