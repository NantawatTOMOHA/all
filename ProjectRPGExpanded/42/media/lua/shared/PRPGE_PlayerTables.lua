-- v0.10.86: tables keyed by player objects (rate limits, caches, per-player trackers).
-- Every reconnect, respawn or split-screen change makes a new IsoPlayer object, and the
-- Kahlua engine does not honour weak keys, so such a table would keep every old player
-- object (with its whole inventory) for as long as the server runs. Registered tables
-- are pruned once per in-game minute: only players who are online (server) or local
-- (client / single player) stay. Use: local t=require('PRPGE_PlayerTables').New()
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local P=PRPGE_PlayerTables or {tables={},names={}}
function P.New(name,t)
 t=t or setmetatable({},{__mode='k'})
 P.tables[#P.tables+1]=t;P.names[#P.tables]=name or ('table'..#P.tables)
 return t
end
-- The player objects that may stay: everyone online on a server, the local players elsewhere.
function P.Live()
 local set={}
 local server=isServer and isServer()
 if server and getOnlinePlayers then
  local ok,list=pcall(getOnlinePlayers)
  if ok and list then for i=0,list:size()-1 do local o=list:get(i);if o then set[o]=true end end end
 end
 if not server and getSpecificPlayer then
  for n=0,3 do local ok,o=pcall(getSpecificPlayer,n);if ok and o then set[o]=true end end
 end
 return set
end
function P.Prune()
 local live=P.Live();local removed=0
 for _,t in ipairs(P.tables) do
  local gone={}
  for k in pairs(t) do if not live[k] then gone[#gone+1]=k end end
  for _,k in ipairs(gone) do t[k]=nil;removed=removed+1 end
 end
 return removed
end
function P.Size()
 local n=0;for _,t in ipairs(P.tables) do for _ in pairs(t) do n=n+1 end end;return n
end
if not PRPGE_PlayerTables and Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(function() pcall(P.Prune) end) end
PRPGE_PlayerTables=P
return P
