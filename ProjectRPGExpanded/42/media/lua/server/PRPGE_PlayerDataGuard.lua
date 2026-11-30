-- Survivor PDA 1.0.5: the server's copy of a player's data is never replaced by an older copy from the player's game
-- (reports: "cannot get XP on a dedicated server").
-- Build 42.21: when a game calls transmitModData on its own player (the vanilla hotbar does it at every change, so do the
-- crafting window and many mods), the server wipes that player's mod data and loads the game's copy into it
-- (ObjectModDataPacket.parse). The game's copy of our data is the one it got at login: the server's XP, level, skill
-- points, prestige, vault, kill and activity ledgers rolled back to it, and the XP update counter with them - the game
-- then ignored every later XP update as out of date until the player logged in again.
-- Now the server keeps its own copy of our keys (by name: RPG*, rpg*, PRPGE*, prpge*, ProjectRPG*; the few the game
-- itself owns are left to it) and a marker table it alone holds; when the marker is gone or replaced, the game's copy
-- came in: our keys are put back at once (every other key is the game's and stays), before any reward is paid (every
-- reward path asks RPG_Server_State.Ensure first) and at least once a second. The player's game then gets the
-- server's data again (at most every 10 s). Multiplayer server only; single player has no second copy.
local G={OWN={'RPG','rpg','PRPGE','prpge','ProjectRPG'},MARK='PRPGE_ServerCopy',EVERY_MS=1000,SNAP_MS=200,SEND_MS=10000,restored=0,
 -- written by the player's own game (carry weight base, HUD and radar positions, alarm stage, launcher position)
 CLIENT={RPG_BaseMaxWeight=true,RPG_BaseEffectiveMaxWeight=true,PRPGE_DangerAlarmStage=true,PRPGE_TreeLauncher=true,
  ProjectRPG_HordeHUD_v1=true,ProjectRPG_ScoutRadarPosition_v1=true}}
local copies=setmetatable({},{__mode='k'})   -- player -> {mark=table,keys={key=value},at=ms,sent=ms}
local logged={}
local function now() return getTimestampMs and tonumber(getTimestampMs()) or 0 end
function G.Active() return type(isServer)=='function' and isServer()==true end
function G.Owned(k)
 if type(k)~='string' or G.CLIENT[k] or k==G.MARK then return false end
 for _,p in ipairs(G.OWN) do if k:sub(1,#p)==p then return true end end
 return false
end
local function snapshot(md,c,t)
 local keys={};for k,v in pairs(md) do if G.Owned(k) then keys[k]=v end end
 c.keys=keys;c.at=t
end
-- true when the player's data had been replaced and was put back
function G.Check(player,force)
 if not player or not G.Active() then return false end
 local md=player:getModData();if not md then return false end
 local c=copies[player];local t=now()
 if c and md[G.MARK]~=c.mark then
  local stale={};for k in pairs(md) do if G.Owned(k) and c.keys[k]==nil then stale[#stale+1]=k end end
  for _,k in ipairs(stale) do md[k]=nil end   -- ours the server had already removed
  for k,v in pairs(c.keys) do if md[k]~=v then md[k]=v end end
  md[G.MARK]=c.mark;c.at=t;G.restored=G.restored+1
  local who='player';pcall(function() who=tostring(player:getUsername()) end)
  if not logged[who] or t<logged[who] or t-logged[who]>600000 then
   logged[who]=t;print('[Survivor PDA] '..who..': an older copy of the player data came from the game; the server copy was put back')
  end
  if not c.sent or t<c.sent or t-c.sent>=G.SEND_MS then c.sent=t;if player.transmitModData then player:transmitModData() end end
  return true
 end
 if not c then c={mark={},keys={}};copies[player]=c;md[G.MARK]=c.mark;snapshot(md,c,t);return false end
 if force or not c.at or t<c.at or t-c.at>=G.SNAP_MS then snapshot(md,c,t) end
 return false
end
-- every reward path asks the state first: check right before it
local okState,State=pcall(require,'RPG_Server_State')
if okState and type(State)=='table' and type(State.Ensure)=='function' and not State.prpgeGuarded then
 local ensure=State.Ensure;State.prpgeGuarded=true
 State.Ensure=function(pl,...) if pl then G.Check(pl) end;return ensure(pl,...) end
end
local last=0
if Events and Events.OnTick then require('PRPGE_Tick').Add(function()
 local t=now();if t>=last and t-last<G.EVERY_MS then return end;last=t
 if not G.Active() or not getOnlinePlayers then return end
 local list=getOnlinePlayers();if not list then return end
 for i=0,list:size()-1 do local p=list:get(i);if p then G.Check(p,true) end end
end) end
return G
