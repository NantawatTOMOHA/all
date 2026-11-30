-- v0.10.42: relays "using a PDA" to nearby players (cosmetic only, no game state).
-- Clients only send a boolean; the server decides who is near and rate-limits.
local S={MODULE='PRPGEPDA',RADIUS=40,MIN_GAP=900}
local last=require('PRPGE_PlayerTables').New('PDAServer.last')   -- v0.10.86
local state=require('PRPGE_PlayerTables').New('PDAServer.state')
local function ms() return getTimestampMs and getTimestampMs() or 0 end
function S.Handle(player,command,args)
 if command~='State' or not player or type(args)~='table' or type(args.on)~='boolean' then return end
 if not (isServer and isServer()) or not sendServerCommand or not getOnlinePlayers then return end
 if player.isDead and player:isDead() then return end
 -- v0.10.51: the pose (reading / using) travels with the state.
 local pose=(args.pose=='use' or args.pose=='read') and args.pose or nil
 local key=tostring(args.on)..'/'..tostring(pose)
 local t=ms();local changed=state[player]~=key
 -- Heartbeats are throttled; a real open/close change always goes through.
 if not changed and last[player] and t-last[player]<S.MIN_GAP then return end
 last[player]=t;state[player]=key
 local id=player.getOnlineID and player:getOnlineID();if not id then return end
 local players=getOnlinePlayers();if not players then return end
 for i=0,players:size()-1 do
  local other=players:get(i)
  if other and other~=player then
   local dx,dy=other:getX()-player:getX(),other:getY()-player:getY()
   if dx*dx+dy*dy<=S.RADIUS*S.RADIUS then sendServerCommand(other,S.MODULE,'State',{id=id,on=args.on,pose=pose}) end
  end
 end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,player,args) if module==S.MODULE then S.Handle(player,command,args) end end)
end
return S
