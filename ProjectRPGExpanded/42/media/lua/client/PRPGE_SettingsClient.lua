local S=require 'PRPGE_Settings'
local C={ready=false,admin=false,message=nil}
function C.CanOpen()
 if not (isClient and isClient()) and not (isServer and isServer()) and not (isMultiplayer and isMultiplayer()) then return true end
 return C.admin==true and require('RPG_Client_BoxAdminUI').CanEdit(getSpecificPlayer and getSpecificPlayer(0))==true
end
-- 1.0.12: ask the server again (an admin role given after joining): the settings server's answer and, until it is yes,
-- the Mystery Box editor's own check (asked before only when the skill tree opened); the values on screen are not reset
function C.Refresh()
 local p=getSpecificPlayer and getSpecificPlayer(0)
 if not (p and isClient and isClient() and sendClientCommand) then return false end
 sendClientCommand(p,'PRPGESettings','Get',{})
 local ok,BX=pcall(require,'RPG_Client_BoxAdminUI')
 if C.admin==true and ok and type(BX)=='table' and BX.RequestPermission and not (BX.permissionKnown==true and BX.adminAllowed==true) then pcall(BX.RequestPermission,p) end
 return true
end
function C.Request(p,command,args)
 command=command or 'Get';args=args or {}
 if not p then return false end
 if command=='Get' then C.ready=false end
 if not (isClient and isClient()) and not (isServer and isServer()) and not (isMultiplayer and isMultiplayer()) then
  if PRPGE_SP_Settings then return PRPGE_SP_Settings(p,command,args) end
 elseif sendClientCommand then sendClientCommand(p,'PRPGESettings',command,args);return true end
 return false
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module~='PRPGESettings' or command~='Snapshot' or type(args)~='table' then return end
 S.user=type(args.access)=='table' and args.access or {};S.users=type(args.users)=='table' and args.users or {}   -- v0.10.100
 C.admin=args.admin==true   -- 1.0.8: the server's answer counts even when the values are refused
 if S.Accept(args.values,args.revision) then C.ready=true;C.message=args.error
 if not C.admin then local panel=PRPGE_SettingsPanelInstance;if panel then panel:removeFromUIManager();PRPGE_SettingsPanelInstance=nil end end end
end) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function(index,p)
 C.Request(p or (getSpecificPlayer and getSpecificPlayer(index or 0)))
end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
 C.ready=false;C.admin=false
 C.Request(getSpecificPlayer and getSpecificPlayer(0))
end) end
return C
