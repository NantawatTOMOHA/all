local A=require 'PRPGE_AscensionCore'
local L=require 'PRPGE_Localization'
local P={pending=nil,message=nil,serial=0}
local function now() return getTimestampMs and getTimestampMs() or 0 end
function P.Send(player,command,nodeId)
 local state=RPG_ClientState and RPG_ClientState.state or {}
 if P.pending and now()-(P.sentAt or 0)<8000 then return false end
 local single=not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer()))
 if single and type(PRPGE_SP_Prestige)~='function' or not single and type(sendClientCommand)~='function' then P.message=L.Get('PrestigeUnavailable');return false end
 local args
 if P.pending then args=P.pending.args;command=P.pending.command
 else
  P.serial=P.serial+1
  args={requestId=tostring(now())..'-'..P.serial..'-'..A.Rank(state)..'-'..tostring((state.prestige or {}).revision or 0),rank=A.Rank(state),revision=(state.prestige or {}).revision or 0,nodeId=nodeId}
  P.pending={args=args,command=command}
 end
 P.sentAt=now();P.message=L.Get('PrestigePending')
 if single then PRPGE_SP_Prestige(player,command,args) else sendClientCommand(player,'PRPGEPrestige',command,args) end
 return true
end
function P.Result(args)
 if type(args)~='table' or not P.pending or args.requestId~=P.pending.args.requestId then return end
 P.pending=nil;P.message=L.Get(args.message or 'PrestigeChanged')
end
Events.OnServerCommand.Add(function(module,command,args) if module=='PRPGEPrestige' and command=='Result' then P.Result(args) end end)
-- Original receiver applies recorded gene purchases but cannot undo an entry
-- removed by a prestige reset. Apply the server's inverse edits idempotently.
Events.OnServerCommand.Add(function(module,command,args)
 if module~='RPGSkillTree' or command~='PushState' or type(args)~='table' or type(args.state)~='table' then return end
 local state=args.state;local undo=state.prpgeGeneUndo
 if type(undo)~='table' or P.lastGeneUndo==undo.revision then return end
 local player=getSpecificPlayer(0)
 if not player or not player.getCharacterTraits then return end
 local Gene=require 'RPG_Shared_GeneTraits';local traits=player:getCharacterTraits()
 for id,action in pairs(undo.edits or {}) do
  if not (state.geneEdits or {})[id] then
   local row=Gene.find(id,action,false)
   if row then pcall(function() if action=='remove' then traits:add(row.trait) else traits:remove(row.trait) end end) end
  end
 end
 P.lastGeneUndo=undo.revision
end)
Events.OnGameStart.Add(function() P.pending=nil;P.message=nil;P.lastGeneUndo=nil end)
return P
