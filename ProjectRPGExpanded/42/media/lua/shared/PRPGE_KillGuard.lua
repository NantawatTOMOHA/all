-- Survivor PDA 1.0.3: everything paid per zombie kill counts only real, distinct zombie deaths, whatever weapon or
-- mod caused them. A modded gun could raise the game's own kill counter (once per pellet or hit) or make one zombie
-- die twice; kill XP, Memory Stones (skill points), Mystery Boxes, Evil items, ammo, the Scout artifact, raid rolls and
-- trader kill jobs then paid for kills that never happened (on a dedicated server levels poured in). Now:
--  * every zombie death is noted with its place and time (OnZombieDead, server or single player);
--  * K.First(zombie,tag): a reward handler pays once per death; the same zombie dying again at the same spot within a
--    few seconds is the same death;
--  * K.Seen(player,n,tag): of n kills read from the kill counter, only as many as the deaths noted near the player
--    that this reward has not paid yet;
--  * K.Allow(player,n): kill XP is capped at a burst of K.BURST kills that refills K.RATE per second;
--  * K.CountReal / K.RealKills: the player's count of real kills (trader kill jobs count with it).
--  * NPC mods (PRPGE_NPCs, only when such a mod is active): a normal NPC's death pays no zombie reward; a bandit's
--    (an NPC hostile to the player) counts as a kill and pays double XP (K.XPFactor; K.Seen's second value).
-- Never on a multiplayer client (the server pays there).
local K={RATE=6,BURST=120,   -- 1.0.4: 6 kills a second, 120 at once (was 3 / 60: big horde fights lost XP)
 RADIUS=100,KEEP_MS=120000,SAME_MS=5000,SAME_TILES=3,MAX_LIST=2000}
local deaths={}          -- {z=zombie,x,y,t,used={tag=true},kind='zombie'|'bandit'|'npc'}
local byZombie={}        -- zombie -> its newest entry
local buckets={}         -- username -> {tokens,t}
local warned={}          -- username -> time of the last "capped" log line
local function now() return getTimestampMs and tonumber(getTimestampMs()) or 0 end
local function mpClient() return type(isClient)=='function' and isClient()==true end
local function where(o)
 local ok,x,y=pcall(function() return o:getX(),o:getY() end)
 if ok and tonumber(x) and tonumber(y) then return tonumber(x),tonumber(y) end
end
-- 1.0.4d: a zombie's network id (the same on the server and in every game), nil without one
local idOff=false
function K.ID(zombie)
 if idOff or not zombie then return nil end
 local ok,v=pcall(function() return zombie:getOnlineID() end)
 if not ok then idOff=true;return nil end
 -- 1.0.5: ids are signed (the game counts through -32768..32767 and never hands out -1): every id but -1 counts
 v=tonumber(v);if v and v~=-1 then return v end
 return nil
end
local function name(p)
 local ok,n=pcall(function() return p:getUsername() end)
 return ok and n and tostring(n) or 'player'
end
local function prune(t)
 local keep,map={},{}
 local start=math.max(1,#deaths-K.MAX_LIST+1)
 for i=start,#deaths do
  local e=deaths[i]
  if t-e.t<=K.KEEP_MS and t>=e.t then keep[#keep+1]=e;map[e.z]=e end
 end
 deaths,byZombie=keep,map
end
local lastPrune=0
-- The entry of this death: the one already noted (same zombie, same spot, a few seconds apart) or a new one.
function K.Note(zombie)
 if not zombie then return nil end
 local t=now()
 if t-lastPrune>10000 or t<lastPrune then prune(t);lastPrune=t end
 local x,y=where(zombie)
 local e=byZombie[zombie]
 if e and t>=e.t and t-e.t<=K.SAME_MS and (not x or not e.x or (math.abs(x-e.x)<=K.SAME_TILES and math.abs(y-e.y)<=K.SAME_TILES)) then
  return e
 end
 local killer=nil
 pcall(function() killer=zombie:getAttackedBy() end)
 local okKind,kind=pcall(function() return require('PRPGE_NPCs').Kind(zombie,killer) end)
 e={z=zombie,x=x,y=y,t=t,used={},kind=okKind and kind or 'zombie',by=killer,id=K.ID(zombie)}   -- 1.0.4d: its killer and network id
 if e.kind~='zombie' then local okB,bm=pcall(function() return require('PRPGE_NPCs').Bandit(zombie) end);e.bm=okB and bm==true end   -- 1.0.12: a Bandits NPC
 deaths[#deaths+1]=e;byZombie[zombie]=e
 return e
end
-- Survivor PDA 1.0.4: a multiplayer client counts the distinct zombie deaths near its own player (once per zombie,
-- normal NPCs never, bandits apart) and tells the server every few seconds; the server pays missed kills from those
-- only when it sees no deaths near that player itself, and never more than the game's kill counter (K.Claim).
local report={n=0,b=0,at=nil,list={}}
function K.OnDeath(zombie)
 if not mpClient() then K.Note(zombie);return end
 local p=getPlayer and getPlayer() or nil;if not p then return end
 local e=K.Note(zombie);if not e or e.used.report then return end
 e.used.report=true
 if e.kind=='npc' or not e.x then return end
 if e.by~=nil and e.by~=p then return end   -- 1.0.4d: killed by someone else (another player, an NPC)
 local px,py=where(p);if not px then return end
 local dx,dy=e.x-px,e.y-py;if dx*dx+dy*dy>K.RADIUS*K.RADIUS then return end
 report.n=report.n+1;if e.kind=='bandit' then report.b=report.b+1 end
 if #report.list<300 then report.list[#report.list+1]={i=e.id or -1,x=math.floor(e.x*10+.5)/10,y=math.floor(e.y*10+.5)/10,b=e.kind=='bandit' and 1 or 0} end   -- 1.0.4d
end
function K.SendReport(force)
 if not mpClient() or report.n<=0 or not sendClientCommand then return false end
 local t=now();if not force and report.at and t>=report.at and t-report.at<1000 then return false end
 local p=getPlayer and getPlayer() or nil;if not p then return false end
 report.at=t;local n,b,ids=report.n,report.b,report.list;report.n,report.b,report.list=0,0,{}
 sendClientCommand(p,'PRPGEKillGuard','Seen',{n=n,b=b,ids=ids});return true   -- 1.0.4d: each death by id and place
end
K._report=report
-- 1.0.4d: every death already paid kill XP (to anyone, by any path), by network id and place: never paid again
local paidId,paidPos,paidPrune={},{},0
local function prunePaid(t)
 if t>=paidPrune and t-paidPrune<=10000 then return end
 paidPrune=t
 local old={};for id,q in pairs(paidId) do if t<q.t or t-q.t>K.KEEP_MS then old[#old+1]=id end end
 for _,id in ipairs(old) do paidId[id]=nil end
 local keep={};for _,q in ipairs(paidPos) do if t>=q.t and t-q.t<=K.KEEP_MS then keep[#keep+1]=q end end;paidPos=keep
end
local function markPaid(id,x,y)
 local t=now();prunePaid(t)
 if id then paidId[id]={x=x,y=y,t=t} elseif x and #paidPos<2000 then paidPos[#paidPos+1]={x=x,y=y,t=t} end
end
-- by id; a reported death (report=true) also by place: within 0.6 tiles of a paid death that had no id
local function isPaid(id,x,y,report)
 local t=now()
 if id then local q=paidId[id]
  if q and t>=q.t and t-q.t<=K.KEEP_MS and (not x or not q.x or (math.abs(x-q.x)<=5 and math.abs(y-q.y)<=5)) then return true end
 end
 if not report or not x then return false end
 for i=#paidPos,1,-1 do local q=paidPos[i]
  if t>=q.t and t-q.t<=K.KEEP_MS and math.abs(x-q.x)<=.6 and math.abs(y-q.y)<=.6 then return true end
 end
 return false
end
K.IsPaid=isPaid
-- Survivor PDA 1.0.6: a death a player's game reports as its companion's kill (Stay With Me): the death the server
-- noted with that id (or within 1 tile of that place), near the player, nobody was paid kill XP for and no other
-- player killed - marked paid; nil when the server never saw it
function K.TakeDeath(player,id,x,y)
 local px,py=where(player);if not px then return nil end
 if id==-1 then id=nil end
 local t=now();local r2=K.RADIUS*K.RADIUS
 for i=#deaths,1,-1 do local e=deaths[i]
  if e.x and t>=e.t and t-e.t<=K.KEEP_MS and not e.used.xp and e.kind~='npc' and not isPaid(e.id,e.x,e.y) then
   local same=(id~=nil and e.id==id) or (id==nil and x~=nil and y~=nil and math.abs(e.x-x)<=1 and math.abs(e.y-y)<=1)
   local other=e.by~=nil and e.by~=player and instanceof(e.by,'IsoPlayer')
   local dx,dy=e.x-px,e.y-py
   if same and not other and dx*dx+dy*dy<=r2 then e.used.xp=true;markPaid(e.id,e.x,e.y);return e end
  end
 end
 return nil
end
-- A reward handler (tag) on a death event: true the first time for this death, false for a repeat.
function K.First(zombie,tag)
 local e=K.Note(zombie);if not e then return false end
 tag=tag or 'any'
 if e.kind=='npc' or e.used[tag] then return false end   -- a normal NPC is not a zombie kill
 if tag=='xp' and isPaid(e.id,e.x,e.y) then e.used[tag]=true;return false end   -- 1.0.4d: already paid from a report
 e.used[tag]=true
 if tag=='xp' then markPaid(e.id,e.x,e.y) end   -- 1.0.4d
 return true
end
-- Kill XP credited to the game's attacker.
function K.Attributed(zombie) return K.First(zombie,'xp') end
-- XP of this death in zombie kills: 1, 2 for a bandit, 0 for a normal NPC.
function K.XPFactor(zombie)
 local e=K.Note(zombie);if not e then return 1 end
 if e.kind=='npc' then return 0 elseif e.kind=='bandit' then return 2 end
 return 1
end
-- n kills read from a kill counter: at most the deaths noted near the player that reward (tag) has not paid yet
-- (normal NPCs never count); the second value: how many of them were bandits.
function K.Seen(player,n,tag)
 n=math.max(0,math.floor(tonumber(n) or 0))
 if n<=0 or not player then return 0,0 end
 local px,py=where(player);if not px then return 0,0 end
 tag=tag or 'any'
 local t=now();local r2=K.RADIUS*K.RADIUS;local got,bandits=0,0
 for i=#deaths,1,-1 do
  local e=deaths[i]
  -- 1.0.4d: never a death killed by someone else, never one already paid kill XP
  if not e.used[tag] and e.kind~='npc' and e.x and t>=e.t and t-e.t<=K.KEEP_MS and (e.by==nil or e.by==player)
   and not (tag=='xp' and isPaid(e.id,e.x,e.y)) then
   local dx,dy=e.x-px,e.y-py
   if dx*dx+dy*dy<=r2 then
    e.used[tag]=true;got=got+1;if e.kind=='bandit' then bandits=bandits+1 end
    if tag=='xp' then markPaid(e.id,e.x,e.y) end   -- 1.0.4d
    if got>=n then break end
   end
  end
 end
 return got,bandits
end
-- What each player's game reported (server side): deaths of the last 30 s, never more than 600 waiting.
K.REPORT_MS=30000
local heard=setmetatable({},{__mode='k'})
function K.Heard(player,args)
 if not player or type(args)~='table' then return false end
 local n=math.max(0,math.min(300,math.floor(tonumber(args.n) or 0)));local b=math.max(0,math.min(n,math.floor(tonumber(args.b) or 0)))
 local t=now();local h=heard[player]
 if not h then h={n=0,b=0,t=t};heard[player]=h end
 if t<h.t or t-h.t>K.REPORT_MS then h.n,h.b=0,0 end
 h.n=math.min(600,h.n+n);h.b=math.min(h.n,h.b+b);h.t=t;h.ever=true
 if type(args.ids)=='table' then   -- 1.0.4d: each death by network id and place (only near this player on the server)
  h.ids=true;local keep={};for _,q in ipairs(h.list or {}) do if t>=q.t and t-q.t<=K.REPORT_MS then keep[#keep+1]=q end end;h.list=keep
  local px,py=where(player);local r=K.RADIUS+20;local c=0
  for _,q in ipairs(args.ids) do
   c=c+1;if c>300 or #h.list>=600 then break end
   if type(q)=='table' then
    local x,y,id=tonumber(q.x),tonumber(q.y),tonumber(q.i)
    if x and y and px and math.abs(x-px)<=r and math.abs(y-py)<=r then
     h.list[#h.list+1]={id=id and id~=-1 and id or nil,x=x,y=y,b=tonumber(q.b)==1,t=t}   -- 1.0.5: -1 = no id
    end
   end
  end
 end
 return true
end
-- The deaths already paid one by one (credited to the player) come off the reported ones: never paid twice.
function K.Direct(player,direct)
 local h=player and heard[player];direct=math.max(0,math.floor(tonumber(direct) or 0))
 if h and direct>0 then h.n=math.max(0,h.n-direct);h.b=math.min(h.b,h.n) end
end
-- One line every 10 minutes per player in the server log: what the counter, the server and the game saw, what paid.
local sums=setmetatable({},{__mode='k'})
function K.Summary(player,delta,direct,missed,paid)
 if not player then return end
 local s=sums[player];local t=now()
 if not s then s={at=t,delta=0,direct=0,missed=0,paid=0,seen=0,reported=0};sums[player]=s end
 s.delta=s.delta+(delta or 0);s.direct=s.direct+(direct or 0);s.missed=s.missed+(missed or 0);s.paid=s.paid+(paid or 0)
 if t<s.at or t-s.at>=600000 then
  print(string.format('[Survivor PDA][KillXP] %s, last 10 min: kill counter +%d, credited kills %d, missed %d (server saw %d, game reported %d), missed paid %d',
   name(player),s.delta,s.direct,s.missed,s.seen,s.reported,s.paid))
  sums[player]={at=t,delta=0,direct=0,missed=0,paid=0,seen=0,reported=0}
 end
end
local function sum(player,field,n) local s=player and sums[player];if s then s[field]=s[field]+(n or 0) end end
function K.SawAny()
 local t=now()
 for i=#deaths,1,-1 do local e=deaths[i];if t>=e.t and t-e.t<=K.KEEP_MS then return true end end
 return false
end
function K.SawNear(player)
 local px,py=where(player);if not px then return false end
 local t=now();local r2=K.RADIUS*K.RADIUS
 for i=#deaths,1,-1 do local e=deaths[i]
  if e.x and t>=e.t and t-e.t<=K.KEEP_MS then local dx,dy=e.x-px,e.y-py;if dx*dx+dy*dy<=r2 then return true end end
 end
 return false
end
local logged={}
local function note(key,text) local t=now();if not logged[key] or t<logged[key] or t-logged[key]>600000 then logged[key]=t;print('[Survivor PDA][KillXP] '..text) end end
-- Survivor PDA 1.0.4: missed kills (the kill counter rose more than the credited deaths). Paid: the larger of the
-- deaths the server saw near the player and the distinct deaths the player's own game counted (both measure the same
-- deaths; the credited ones already came off), never more than the counter - so a server that sees only some deaths,
-- or none, still pays every real kill, and a gun counting pellets still pays one per zombie. A game that never
-- reported (an older client) on a server that sees no deaths at all is paid from the counter, under the rate ceiling.
function K.Claim(player,n)
 local got,bandits=K.Seen(player,n,'xp')
 n=math.max(0,math.floor(tonumber(n) or 0))
 sum(player,'seen',got)
 local h=player and heard[player]
 if h and h.ids then   -- 1.0.4d: the reported deaths nobody was paid for, each once (whatever arrived first)
  local t=now();local rep,rb,keep=0,0,{}
  for _,q in ipairs(h.list or {}) do
   if t>=q.t and t-q.t<=K.REPORT_MS and not isPaid(q.id,q.x,q.y,true) then
    if got+rep<n then markPaid(q.id,q.x,q.y);rep=rep+1;if q.b then rb=rb+1 end else keep[#keep+1]=q end
   end
  end
  h.list=keep;h.n,h.b=0,0;sum(player,'reported',rep)
  if rep>0 then note('reports','some zombie deaths do not reach the server: kills follow the deaths each game saw, each paid once') end
  return got+rep,bandits+rb
 end
 if h and h.ever then
  local t=now();if t<h.t or t-h.t>K.REPORT_MS then h.n,h.b=0,0 end
  local rep=math.min(n,h.n);sum(player,'reported',h.n)
  local b=math.min(h.b,rep);h.n=h.n-rep;h.b=math.max(0,h.b-b)
  if rep>got then note('reports','some zombie deaths do not reach the server: kills follow the deaths each game saw (never more than the kill counter)') end
  return math.max(got,rep),math.max(bandits,b)
 end
 if got<n and not K.SawAny() then
  note('blind','no zombie deaths seen here and no reports yet: kills follow the kill counter (rate ceiling '..K.RATE..' a second)')
  return n,bandits
 end
 return got,bandits
end
-- 1.0.12: single player with Bandits - its death handler takes a bandit the player killed back off the game's kill
-- counter, so the counter never pays it: this death, a hostile Bandits NPC this player killed near them, not paid yet
-- -> 1 (marked paid), else 0
function K.TakeBandit(player,zombie)
 local e=byZombie[zombie];if not (e and e.bm and e.kind=='bandit') then return 0 end
 if e.used.xp or e.by~=player or not e.x or isPaid(e.id,e.x,e.y) then return 0 end
 local px,py=where(player);if not px then return 0 end
 local dx,dy=e.x-px,e.y-py;if dx*dx+dy*dy>K.RADIUS*K.RADIUS then return 0 end
 e.used.xp=true;markPaid(e.id,e.x,e.y);return 1
end
-- The rate ceiling of kill XP: how many of n kills may pay now.
function K.Allow(player,n)
 n=math.max(0,math.floor(tonumber(n) or 0))
 if n<=0 or not player then return 0 end
 local who=name(player);local t=now()
 local b=buckets[who]
 if not b or t<b.t then b={tokens=K.BURST,t=t};buckets[who]=b end
 b.tokens=math.min(K.BURST,b.tokens+(t-b.t)*K.RATE/1000);b.t=t
 local ok=math.min(n,math.floor(b.tokens))
 b.tokens=b.tokens-ok
 if ok<n and (not warned[who] or t-warned[who]>60000 or t<warned[who]) then
  warned[who]=t
  print(string.format('[Survivor PDA][KillXP] %s: %d kill(s) over the rate limit not paid (%d per second, burst %d)',who,n-ok,K.RATE,K.BURST))
 end
 return ok
end
-- The player's real kills (kept in the RPG state, saved with the player): what trader kill jobs count.
local function state(p)
 local ok,s=pcall(function() return require('RPG_Server_State').Ensure(p) end)
 if ok and type(s)=='table' then return s end
end
function K.CountReal(player,n)
 n=math.max(0,math.floor(tonumber(n) or 0));local s=player and state(player)
 if s and n>0 then s.prpgeRealKills=(tonumber(s.prpgeRealKills) or 0)+n end
end
function K.RealKills(player)
 local s=player and state(player)
 return s and math.max(0,math.floor(tonumber(s.prpgeRealKills) or 0)) or 0
end
function K.Reset() deaths,byZombie,buckets,warned,lastPrune={},{},{},{},0;paidId,paidPos,paidPrune={},{},0 end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(K.OnDeath) end
-- 1.0.4: the client sends its count every second (only when it has one); the server keeps what it hears
if Events and Events.OnTick then require('PRPGE_Tick').Add(function() pcall(K.SendReport) end,20,'KillReports') end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,player,args)
 if module=='PRPGEKillGuard' and command=='Seen' then pcall(K.Heard,player,args) end
end) end
return K
