-- Survivor PDA 1.0.9: keep progress after death (player suggestion from a 20-player server). Setting
-- 'Keep progress after death' (sandbox, PDA settings, admin console): 1 Off (the game's way: a new survivor starts at
-- level 1), 2 level + XP + every point back (the bought nodes refunded: the new survivor builds the tree again),
-- 3 everything (level, XP, points, nodes, prestige, as they were). Items, skills and the body always start fresh.
-- How: every survivor gets an id in its mod data the first time the server sees it. While the setting is on, the
-- server keeps a copy of each survivor's progress by player name (at death, and every 30 s while alive: the death event
-- may not reach a server). A survivor with no id whose player has a copy is that player's next survivor: the copy is
-- given back once (never more XP than the copy had, never onto an older survivor) and dropped. Server only (SP and MP).
local K={KEY='PRPGE_KeptProgress',SNAP_S=30,OFF=1,POINTS=2,ALL=3}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function authority() return not (isClient and isClient()) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
function K.Mode()
 local ok,v=pcall(function() return require('PRPGE_Settings').Get('KeepProgressOnDeath') end)
 v=ok and tonumber(v) or K.OFF;if v~=K.POINTS and v~=K.ALL then return K.OFF end;return v
end
local function store() if not ModData or not ModData.getOrCreate then return {} end;return ModData.getOrCreate(K.KEY) end
local function uname(p) local ok,u=pcall(function() return p:getUsername() end);u=ok and u and tostring(u) or '';return u end
local function deep(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t) do o[k]=deep(v) end;return o end
local seq=0
local function newId() seq=seq+1;return tostring(ms())..'-'..tostring(seq)..'-'..tostring(ZombRand and ZombRand(1000000) or 0) end
local function players()
 local t={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then t[1]=p end
 elseif getOnlinePlayers then local l=getOnlinePlayers();if l then for i=0,l:size()-1 do t[#t+1]=l:get(i) end end end
 return t
end
-- 1.0.12 (report 'after death it starts from 0'): the server's data guard takes its copy of the survivor's data now,
-- so the progress just given back is what it puts back when the survivor's game sends its own older data
function K.Guard(p)
 if not (isServer and isServer()) then return end   -- (a server only: single player has no second copy)
 local ok,G=pcall(require,'PRPGE_PlayerDataGuard');if ok and type(G)=='table' and G.Check then pcall(G.Check,p,true) end
end
K.PENDING_MS=300000
-- the copy of one survivor's progress (never of a dead body's fresh data)
function K.Snapshot(p,dead)
 if K.Mode()==K.OFF or not p then return false end
 local md=p:getModData();local id=md and md.PRPGE_CharId;local u=uname(p)
 if not id or u=='' then return false end
 local st=md.RPGSkillTree;if type(st)~='table' then return false end
 local s={};for k,v in pairs(st) do if k~='ui' then s[k]=deep(v) end end
 -- 1.0.12: a copy given to this player's new survivor a moment ago stays until the survivor has at least its XP
 local old=store()[u]
 if type(old)=='table' and old.to and ms()-(tonumber(old.at) or 0)<K.PENDING_MS and (tonumber(s.totalXP) or 0)<(tonumber(old.state and old.state.totalXP) or 0) then return false end
 store()[u]={id=id,at=ms(),dead=dead==true,state=s}
 return true
end
-- the copy given to the player's next survivor
function K.Restore(p,snap,mode)
 local State=require 'RPG_Server_State';local d=State.Ensure(p);local s=snap.state or {}
 if (tonumber(d.totalXP) or 0)>(tonumber(s.totalXP) or 0) then return false end   -- never less than this survivor has
 if mode==K.ALL then
  for k,v in pairs(s) do d[k]=deep(v) end
 else
  d.level=tonumber(s.level) or 1;d.xp=tonumber(s.xp) or 0;d.totalXP=tonumber(s.totalXP) or 0
  if tonumber(s.resetPoints) then d.resetPoints=tonumber(s.resetPoints) end
  if tonumber(s.resetEarnedTotal) then d.resetEarnedTotal=tonumber(s.resetEarnedTotal) end
  -- every point back: the free ones and those in nodes and gene edits (the tree is built again)
  d.skillPoints=tonumber(s.skillPoints) or 0   -- (1.0.12 report) the total earned; the spent ones were counted twice
  d.spentPoints=0;d.geneSpentPoints=0;d.nodes={};d.geneEdits={}
 end
 State.Ensure(p)   -- the next-level XP and the rest put right
 local okC,Commands=pcall(require,'RPG_Server_Commands');if okC and type(Commands)=='table' and Commands.SyncPlayer then pcall(Commands.SyncPlayer,p) end
 print('[Survivor PDA] progress kept after death for '..uname(p)..' (level '..tostring(d.level)..', mode '..tostring(mode)..')')
 return true
end
-- a survivor the server sees: an old one keeps its id; a new one gets an id and, if its player has a copy, the copy
function K.Check(p)
 if not p or (p.isDead and p:isDead()) then return false end
 local md=p:getModData();if not md or md.PRPGE_CharId then return false end
 K.Guard(p);if md.PRPGE_CharId then return false end   -- 1.0.12: the guard's copy first
 md.PRPGE_CharId=newId()
 local u=uname(p);if u=='' then return false end
 local all=store();local snap=all[u];local mode=K.Mode()
 if not snap or mode==K.OFF or snap.id==md.PRPGE_CharId then K.Guard(p);return false end
 -- 1.0.12: the copy stays (the survivor's own copy replaces it); a survivor that already has its progress is not given it again
 if snap.to then
  local cur=type(md.RPGSkillTree)=='table' and tonumber(md.RPGSkillTree.totalXP) or 0
  if cur>=(tonumber(snap.state and snap.state.totalXP) or 0) then snap.to=md.PRPGE_CharId;K.Guard(p);return false end
 end
 snap.to=md.PRPGE_CharId;snap.at=ms()
 local done=K.Restore(p,snap,mode);K.Guard(p)
 return done
end
local lastSnap=-1e12
function K.Run()
 if not authority() then return end
 local list=players();local t=ms();local snapNow=t-lastSnap>=K.SNAP_S*1000
 if snapNow then lastSnap=t end
 for _,p in ipairs(list) do
  local ok,err=pcall(K.Check,p);if not ok then print('[Survivor PDA] keep progress: '..tostring(err)) end
  if snapNow and not (p.isDead and p:isDead()) then pcall(K.Snapshot,p,false) end
 end
end
if authority() then
 require('PRPGE_Tick').Add(K.Run,60,'KeepProgress')
 local function died(c) if c and instanceof and instanceof(c,'IsoPlayer') then pcall(K.Snapshot,c,true) end end
 if Events and Events.OnPlayerDeath then Events.OnPlayerDeath.Add(died) end
 if Events and Events.OnCharacterDeath then Events.OnCharacterDeath.Add(died) end
end
PRPGE_KeepProgressServer=K
return K
