-- media/lua/client/RPG_Client_Main.lua
print("RPG_Client_Main loaded!")

-------------------------------------------------
-- Load order (important)
-- 1) Commands  : client -> server wrappers
-- 2) Receiver  : server -> client PushState handler
-- 3) UI        : XPBar (and later SkillTree UI)
-------------------------------------------------
require "RPG_Client_Commands"
require "RPG_Client_Receiver"
require "RPG_Client_XPBar"
require "RPG_Client_SkillTreeUI"
require "RPG_Client_LevelTable"

-------------------------------------------------
-- Request initial sync after connect / game start
-------------------------------------------------
local MODULE = "RPGSkillTree"
local CMD_REQUEST_SYNC = "RequestSync"

local function RequestSync()
    local pl = getPlayer()
    if not pl then return end
    if RPG_ClientCommands and RPG_ClientCommands.RequestSync
        and RPG_ClientCommands.RequestSync() then
        print("RPG -> RequestSync completed (SP/MP)")
    end
end

-- 싱글/호스트/클라 모두에서 시작 시 1회 요청
Events.OnGameStart.Add(RequestSync)

-- 멀티에서 접속 타이밍이 꼬일 수 있어서, 플레이어 생성 이후에도 한 번 더
if Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function()
        RequestSync()
    end)
end

return true
