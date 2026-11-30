-- Project RPG v43: display one message for each new Lucky XP award.
-- Duplicate deliveries are filtered by the server-issued event ID, not by time.
local MODULE = 'RPGSkillTree'
local COMMAND = 'LuckyXPProc'
local MESSAGE = "Massive XP gained. It's a lucky day."

local seen = {}
local seenOrder = {}
local MAX_REMEMBERED = 256

local function onServerCommand(module, command, args)
    if module ~= MODULE or command ~= COMMAND then return end
    if type(args) ~= 'table' then return end
    local procs = tonumber(args.procs)
    local id = tonumber(args.noticeId)
    if not procs or procs <= 0 or not id then return end
    if seen[id] then return end

    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
    if not player or (player.isDead and player:isDead()) then return end
    if not player.Say then return end

    -- Mark as delivered before the UI call so re-entrant packets cannot repeat.
    seen[id] = true
    seenOrder[#seenOrder + 1] = id
    if #seenOrder > MAX_REMEMBERED then
        local old = table.remove(seenOrder, 1)
        seen[old] = nil
    end
    local message = MESSAGE
    -- Use the local client's selected language. Fall back safely to v43 text.
    if type(getText) == 'function' then
        local ok, localized = pcall(getText, 'UI_RPG_LuckyXP_Proc')
        if ok and type(localized) == 'string' and localized ~= ''
            and localized ~= 'UI_RPG_LuckyXP_Proc' then
            message = localized
        end
    end
    if procs > 1 then
        message = message .. ' (x' .. tostring(math.floor(procs)) .. ')'
    end
    player:Say(message)
end

if Events and Events.OnServerCommand and Events.OnServerCommand.Add then
    Events.OnServerCommand.Add(onServerCommand)
end
return true
