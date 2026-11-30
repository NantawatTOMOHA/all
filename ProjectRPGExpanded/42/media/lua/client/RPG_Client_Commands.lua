-------------------------------------------------
-- RPG_ClientCommands.lua
-------------------------------------------------
local MODULE = "RPGSkillTree"
local HUDConfig=require 'RPG_Shared_HUDConfig'

local CMD_REQUEST_SYNC  = "RequestSync"
local CMD_SET_XPBAR_POS = "SetXPBarPos"
local CMD_TOGGLE_NODE   = "ToggleNode"
local CMD_RESET_NODES   = "ResetNodes"

RPG_ClientCommands = RPG_ClientCommands or {}

-------------------------------------------------
-- 내부 전송 헬퍼
-------------------------------------------------
local function send(command, args)
    local pl = getPlayer()
    if not pl then return false end
    if isMultiplayer ~= nil and not isMultiplayer() then
        if type(RPG_SP_DispatchCommand) == "function" then
            return RPG_SP_DispatchCommand(pl, command, args or {}) == true
        end
        -- Server folder may not have finished loading. Receiver retries sync.
        return false
    end
    sendClientCommand(pl, MODULE, command, args or {})
    return true
end

-------------------------------------------------
-- 서버 상태 요청
-------------------------------------------------
function RPG_ClientCommands.RequestSync()
    return send(CMD_REQUEST_SYNC, {})
end

-------------------------------------------------
-- XPBar 위치/상태 저장 (기존 호환 유지)
-- ⚠️ visible 없음 (기존 코드용)
-------------------------------------------------
function RPG_ClientCommands.SaveXPBar(x, y, locked, scale)
    local args = {}
    if type(x) == "number" then args.x = x end
    if type(y) == "number" then args.y = y end
    if type(locked) == "boolean" then args.locked = locked end
    if type(scale) == "number" then args.scale = scale end
    send(CMD_SET_XPBAR_POS, args)
end

-------------------------------------------------
-- ✅ XPBar 위치 + 표시여부까지 저장 (신규)
-- SkillTree XPBarToggle 버튼에서 사용
-------------------------------------------------
function RPG_ClientCommands.SaveXPBarPos(args)
    if type(args) ~= "table" then args = {} end

    local sendArgs = {}

    if HUDConfig.finite(args.x) then sendArgs.x = args.x end
    if HUDConfig.finite(args.y) then sendArgs.y = args.y end
    if type(args.locked) == "boolean" then sendArgs.locked = args.locked end
    if HUDConfig.finite(args.scale) then sendArgs.scale = args.scale end

    -- ✅ 핵심: XPBar 표시 여부
    if type(args.visible) == "boolean" then
        sendArgs.visible = args.visible
    end
    -- 1.00.79: forward only the additional cosmetic HUD preference fields.
    HUDConfig.apply('xp',sendArgs,args)

    send(CMD_SET_XPBAR_POS, sendArgs)
end

-------------------------------------------------
-- 노드 토글
-------------------------------------------------
function RPG_ClientCommands.ToggleNode(nodeId)
    if type(nodeId) ~= "string" or nodeId == "" then return end
    send(CMD_TOGGLE_NODE, { nodeId = nodeId })
end

function RPG_ClientCommands.GeneEditTrait(action, traitId)
    if (action ~= "add" and action ~= "remove") or type(traitId) ~= "string" then return false end
    return send("GeneEditTrait", {action=action, traitId=traitId})
end

-------------------------------------------------
-- 노드 리셋
-------------------------------------------------
function RPG_ClientCommands.ResetNodes()
    send(CMD_RESET_NODES, {})
end

return true
