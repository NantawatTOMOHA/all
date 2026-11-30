-- Survivor PDA 1.0.5: mail from the people of Project A-Life (only while that mod is active; never a dependency).
-- Living A-Life NPCs of this world write through the PDA (server-authoritative, once an in-game hour):
--  * intro: someone the player never met tells who they are and which group they belong to;
--  * news: a group the player knows writes about itself and the world;
--  * warn: a friendly or neutral group warns about a hostile crew that is alive in this world;
--  * loss: one of a known group died - a living member tells (the dead are read from A-Life's own records);
--  * blame: the player killed one of them - a living member writes in anger;
--  * threat: a hostile crew writes; trick: a hostile crew poses as a friendly group and asks for supplies through a
--    delivery mission (PRPGE_StoryServer, manual missions of PRPGE_ALifeMailData) and keeps what is sent;
--  * demand: a crew of an outlaw group wants a tribute (a delivery mission). Paid: a truce with that faction (no threats,
--    demands or tricks from it for S.TRUCE_HOURS). Refused or unanswered, a ladder (strikes kept S.STRIKE_KEEP hours):
--    the first time a warning (a careful faction: hostile for a day, A-Life's 'provoked'); again: hostile in A-Life
--    (Reputation.escalate 'attack') and A-Life's own raid warning (RaidDirector.warn: its scouts come; a full raid only
--    when A-Life's rules allow), never over a raid A-Life prepares; a faction already hostile only sends the raid;
--  * help: a friendly or neutral faction the player knows asks for supplies. Sent: A-Life's own good deed
--    ('answered_call': personal reputation and that faction's standing). Refused or unanswered: they are let down
--    (personal reputation, 'party_fail'); after S.SNUBS of them that faction stops asking for S.NOASK_HOURS.
-- Every faction mission is listed on the PDA under Operations > FACTION AFFAIRS with that faction's standing and what
-- the answer did (vars.o). At most S.FACTION_MAX open at once, never two from one faction; survivor missions are apart.
-- An answer that times out while the player is away is applied when the player is next online.
-- A-Life is read (ActorRegistry.each, Catalog.faction, Reputation.statusFor, Names) and written only through its own
-- calls (Reputation.escalate, PersonalRep.onDeed, Standing.onDeed, RaidDirector.warn); nobody dead writes.
-- Frequency: the survivor mail setting (off / rare / normal / frequent) and Mail on. Stored in ModData PRPGE_ALifeMail.
local Mail=require 'PRPGE_MailServer'
local D=require 'PRPGE_ALifeMailData'
local S={STORE='PRPGE_ALifeMail',FIRST={3,8},NEAR=2500,EVENTS=40,DEATH_PER_HOUR=2,TRICK_GAP=72,KILL_KEEP=48,EVENT_HOURS=24,SAMPLE=40,REGULAR_PER_HOUR=6,DEMAND_GAP=96,DEMAND_DAY=3,TRUCE_HOURS=120,
 HELP_GAP=72,HELP_DAY=2,SNUBS=3,NOASK_HOURS=336,STRIKE_KEEP=720,FACTION_MAX=2}
S.budget=0
S.GAPS={false,{18,36},{9,18},{5,10}}   -- in-game hours between two regular mails, by the survivor mail setting
S.WEIGHT={intro=4,news=3,warn=2,threat=1,trick=1,demand=2,help=2}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
local function roll() return ZombRandFloat and ZombRandFloat(0,1) or (ZombRand and ZombRand(10000)/10000) or .5 end
S.Roll=roll
local function between(r,a) return a[1]+(a[2]-a[1])*r end
function S.Hours()
 local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end)
 return ok and tonumber(h) or 0
end
local function AL() return type(ProjectALife)=='table' and ProjectALife or nil end
-- On only with A-Life active (by its mod id) and its records present, and mail on.
function S.On()
 local ok,C=pcall(require,'PRPGE_Compat')
 if not (ok and type(C)=='table' and C.Active and C.Active('ProjectALifeNPCs')) then return false end
 local A=AL();local R=A and A.ActorRegistry
 return type(R)=='table' and type(R.each)=='function' and Mail.Enabled()
end
function S.Option()
 local v=tonumber(require('PRPGE_Settings').Get('SurvivorMail'))
 if not v or v<1 or v>4 then return 3 end
 return math.floor(v)
end
function S.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(S.STORE) or S._mem
 if not d then S._mem={};d=S._mem end
 d.known=d.known or {};d.users=d.users or {};d.events=d.events or {};d.kills=d.kills or {};d.seq=tonumber(d.seq) or 0
 return d
end
function S.User(d,u)
 local b=d.users[u]
 if not b then b={contacts={},used={},n=0,ev=d.seq};d.users[u]=b end
 b.contacts=b.contacts or {};b.used=b.used or {};b.n=tonumber(b.n) or 0;b.ev=tonumber(b.ev) or d.seq
 return b
end
----------------------------------------------------------------------------
-- A-Life lookups (each guarded: a missing or changed function means nothing, never an error).
----------------------------------------------------------------------------
local function call(f,...) if type(f)~='function' then return nil end;local ok,v,w=pcall(f,...);if ok then return v,w end end
function S.Faction(id) local A=AL();local C=A and A.Catalog;return C and call(C.faction,id) or nil end
function S.FactionName(id)
 local f=S.Faction(id);local g=type(f)=='table' and f.general;local n=type(g)=='table' and g.name
 return type(n)=='string' and n~='' and n or nil
end
-- the kind of group: A-Life's own bloc (FactionSpawnRules.blocOf also knows the stock factions without one); a faction
-- with none (every faction made in A-Life's creator) is an outlaw crew when it meets players hostile or wary by default
S.GROUPS={}
function S.Group(id)
 local g=S.GROUPS[id];if g then return g end
 local f=S.Faction(id);local r=type(f)=='table' and f.relations
 local A=AL();local SR=A and A.FactionSpawnRules
 local bloc=SR and type(f)=='table' and call(SR.blocOf,f) or nil
 if (bloc==nil or bloc=='') and type(r)=='table' then bloc=r.bloc end
 g=D.GROUP[tostring(bloc or '')]
 if not g then local pl=type(r)=='table' and tostring(r.player or '') or '';g=(pl=='hostile' or pl=='careful') and 'outlaw' or 'civilian' end
 if type(f)=='table' then S.GROUPS[id]=g end   -- kept for this hourly pass (S.Tick clears it: an admin may edit a faction)
 return g
end
-- the player's standing with a faction: 'friendly', 'neutral', 'careful' or 'hostile' (A-Life's own)
function S.Status(p,id) local A=AL();local R=A and A.Reputation;local s=R and call(R.statusFor,p,id);return type(s)=='string' and s or 'neutral' end
-- the name A-Life gave the person (its own Names.of reads the same field; read directly: no call per NPC each hour)
function S.Name(rec)
 local m=type(rec)=='table' and rec.memory;local n=type(m)=='table' and m.personName
 if type(n)=='string' and n~='' then return n end
 local A=AL();local N=A and A.Names;n=N and call(N.of,rec);return type(n)=='string' and n~='' and n or nil
end
-- met in person (A-Life marks it when an NPC introduces itself to a player)
function S.Met(rec,key)
 local m=type(rec)=='table' and rec.memory;local t=type(m)=='table' and m.introducedTo
 return type(t)=='table' and key~=nil and t[tostring(key)]==true
end
function S.Key(p) local A=AL();local R=A and A.Reputation;local k=R and call(R.playerKey,p);return k or user(p) end
function S.FakeName()
 local A=AL();local N=A and A.Names;local seed=math.floor(roll()*2000000000)
 local first,last=nil,nil;if N then first,last=call(N.draw,seed,roll()<.5,nil) end
 if type(first)~='string' or first=='' then return nil end
 return (N and call(N.compose,first,last,nil)) or (first..' '..tostring(last or ''))
end
----------------------------------------------------------------------------
-- The world: who is alive (by faction), who died since the last look. The first look only remembers.
----------------------------------------------------------------------------
function S.Scan(d,now)
 local A=AL();local R=A.ActorRegistry;local byFaction,deaths,seen={},{},{};local all={}
 local first=d.scanned~=true
 call(R.each,function(rec)
  local uid=type(rec)=='table' and rec.uid
  if type(uid)=='string' then
   seen[uid]=true
   local dead=rec.lifecycle=='dead';local was=d.known[uid]
   if dead then
    if was=='a' and not first then deaths[#deaths+1]=rec end
    d.known[uid]='d'
   else
    d.known[uid]='a'
    local f=rec.factionId
    if type(f)=='string' and S.Name(rec) then local l=byFaction[f];if not l then l={};byFaction[f]=l end;l[#l+1]=rec;all[#all+1]=rec end
   end
  end
 end)
 local gone={};for uid in pairs(d.known) do if not seen[uid] then gone[#gone+1]=uid end end
 for _,uid in ipairs(gone) do d.known[uid]=nil end
 local old={};for uid,k in pairs(d.kills) do if type(k)~='table' or now-(tonumber(k.h) or 0)>S.KILL_KEEP then old[#old+1]=uid end end
 for _,uid in ipairs(old) do d.kills[uid]=nil end
 d.scanned=true;S.all=all
 for _,rec in ipairs(deaths) do
  if type(rec.factionId)=='string' then
   d.seq=d.seq+1
   local k=d.kills[rec.uid]
   d.events[#d.events+1]={id=d.seq,f=rec.factionId,dn=S.Name(rec) or '?',k=type(k)=='table' and k.u or nil,h=now}
  end
 end
 while #d.events>S.EVENTS do table.remove(d.events,1) end
 return byFaction
end
----------------------------------------------------------------------------
-- Choosing who writes.
----------------------------------------------------------------------------
local function where(p) local ok,x,y=pcall(function() return p:getX(),p:getY() end);if ok then return tonumber(x),tonumber(y) end end
local function dist2(rec,px,py)
 local w=rec.worldPosition;if type(w)~='table' or not px then return math.huge end
 local dx,dy=(tonumber(w.x) or 0)-px,(tonumber(w.y) or 0)-py;return dx*dx+dy*dy
end
-- one of list, preferring the people within S.NEAR tiles of the player
function S.Pick(list,p)
 if type(list)~='table' or #list==0 then return nil end
 local px,py=where(p);local near={};local r2=S.NEAR*S.NEAR
 for _,rec in ipairs(list) do if dist2(rec,px,py)<=r2 then near[#near+1]=rec end end
 local l=#near>0 and near or list
 return l[1+math.floor(roll()*#l)%#l]
end
-- the people of each kind that can write to this player now
-- the people who can write to this player now, from a sample of at most S.SAMPLE of the living (the nearest first):
-- the player's standing is asked once per faction met in the sample (bounded work, however big the world)
function S.Writers(p,b,byFaction,now)
 local key=S.Key(p);local out={stranger={},known={},hostile={},outlaw={},hostileF={},crook={},ally={}}
 local truce=type(b.truce)=='table' and b.truce or {};local noask=type(b.noask)=='table' and b.noask or {}
 local all=S.all or {};local n=#all;if n==0 then return out end
 for _,rec in ipairs(all) do local f=rec.factionId;if not b.contacts[f] and S.Met(rec,key) then b.contacts[f]=true end end   -- plain reads
 local px,py=where(p);local r2=S.NEAR*S.NEAR;local near={}
 for _,rec in ipairs(all) do if dist2(rec,px,py)<=r2 then near[#near+1]=rec end end
 local pick={}
 local src=#near>0 and near or all
 if #src<=S.SAMPLE then for _,rec in ipairs(src) do pick[#pick+1]=rec end
 else for _=1,S.SAMPLE do pick[#pick+1]=src[1+math.floor(roll()*#src)%#src] end end
 if #pick<S.SAMPLE and src~=all then for _=1,S.SAMPLE-#pick do pick[#pick+1]=all[1+math.floor(roll()*n)%n] end end
 local st,hf={},{}
 for _,rec in ipairs(pick) do
  local f=rec.factionId
  if st[f]==nil then st[f]=S.Status(p,f) end
  local calm=(tonumber(truce[f]) or -1)>(now or 0)   -- a truce: this crew leaves the player alone
  local crook=S.Group(f)=='outlaw' and st[f]~='friendly' and not calm
  if crook then out.crook[#out.crook+1]=rec end
  if st[f]=='hostile' then
   out.hostile[#out.hostile+1]=rec
   if not hf[f] then hf[f]=true;out.hostileF[#out.hostileF+1]=f end
   if crook then out.outlaw[#out.outlaw+1]=rec end
  elseif b.contacts[f] then
   out.known[#out.known+1]=rec
   -- a group that can ask for help: known, friendly or neutral, not a crew, not tired of being refused
   if not crook and S.Group(f)~='outlaw' and (st[f]=='friendly' or st[f]=='neutral' or st[f]=='allied') and not ((tonumber(noask[f]) or -1)>(now or 0)) then out.ally[#out.ally+1]=rec end
  else out.stranger[#out.stranger+1]=rec end
 end
 return out
end
----------------------------------------------------------------------------
-- Sending.
----------------------------------------------------------------------------
-- a text variant this player has not had yet (all used: any)
function S.Variant(b,kind,g)
 local n=D.COUNT[kind] or 1;local key=kind..(D.PER_GROUP[kind] and ('_'..g) or '')
 local used=b.used[key];if type(used)~='table' then used={};b.used[key]=used end
 local free={};for i=1,n do if not used[i] then free[#free+1]=i end end
 if #free==0 then used={};b.used[key]=used;for i=1,n do free[i]=i end end
 local v=free[1+math.floor(roll()*#free)%#free];used[v]=true
 return v
end
function S.Send(u,b,kind,rec,extra)
 local f=rec.factionId;local g=S.Group(f)
 local fields={sys='ALife',k=kind,g=g,n=S.Variant(b,kind,g),fn=S.Name(rec) or '?',fac=S.FactionName(f) or '?'}
 for k,v in pairs(extra or {}) do fields[k]=v end
 if kind~='threat' then b.contacts[f]=true end
 b.n=b.n+1
 return Mail.SystemMail(u,fields)
end
-- the faction missions open now: too many, or one from this faction already (f nil: count only)
function S.Busy(sb,f)
 local n=0
 for _,m in ipairs(type(sb)=='table' and sb.list or {}) do
  if m.state=='active' and D.IsFaction(m.st) then n=n+1;if f and type(m.vars)=='table' and m.vars.fid==f then return true end end
 end
 return n>=S.FACTION_MAX
end
local function story() local okS,St=pcall(require,'PRPGE_StoryServer');if okS and type(St)=='table' and St.Start and St.User and St.Data then return St end end
-- a hostile crew poses as a friendly group: a delivery mission whose supplies are lost
function S.Trick(u,b,w,now,p)
 if #w.outlaw==0 or now-(tonumber(b.trickAt) or -1e9)<S.TRICK_GAP then return false end
 local St=story();if not St then return false end
 local sb=St.User(St.Data(),u);if S.Busy(sb) then return false end
 local ids={};for _,id in ipairs(D.TRICKS) do if not sb.started[id] then ids[#ids+1]=id end end
 if #ids==0 then return false end
 local crew=w.outlaw[1+math.floor(roll()*#w.outlaw)%#w.outlaw]
 local masks={};for _,rec in ipairs(w.known) do masks[#masks+1]=rec.factionId end
 if #masks==0 then for _,rec in ipairs(w.stranger) do masks[#masks+1]=rec.factionId end end
 local maskF=#masks>0 and masks[1+math.floor(roll()*#masks)%#masks] or nil;local mask=maskF and S.FactionName(maskF) or nil
 local from=S.FakeName()
 if not (mask and from) then return false end
 local id=ids[1+math.floor(roll()*#ids)%#ids]
 if not St.Start(u,id,{from=from,group=mask,real=S.FactionName(crew.factionId) or '?',kind='help',rel=p and S.Status(p,maskF) or nil}) then return false end   -- it looks like a help request
 b.trickAt=now;b.n=b.n+1
 return true
end
-- a crew demands a tribute: a delivery mission from one of its living members (its faction id kept for the answer)
function S.Demand(u,b,w,now,p)
 local St=story();if not St then return false end
 local rec=S.Pick(w.crook,p);if not rec then return false end
 local sb=St.User(St.Data(),u);if S.Busy(sb,rec.factionId) then return false end
 local id=D.DEMANDS[1+math.floor(roll()*#D.DEMANDS)%#D.DEMANDS]
 local name,group=S.Name(rec),S.FactionName(rec.factionId)
 if not (name and group) then return false end
 if not St.Start(u,id,{from=name,group=group,fid=rec.factionId,uid=rec.uid,kind='demand',rel=S.Status(p,rec.factionId)}) then return false end
 b.demandAt=now;b.n=b.n+1;b.contacts[rec.factionId]=true
 return true
end
-- a faction the player knows asks for help: a delivery mission from one of its living members
function S.Help(u,b,w,now,p)
 local St=story();if not St then return false end
 local rec=S.Pick(w.ally,p);if not rec then return false end
 local sb=St.User(St.Data(),u);if S.Busy(sb,rec.factionId) then return false end
 local id=D.HELPS[1+math.floor(roll()*#D.HELPS)%#D.HELPS]
 local name,group=S.Name(rec),S.FactionName(rec.factionId)
 if not (name and group) then return false end
 if not St.Start(u,id,{from=name,group=group,fid=rec.factionId,uid=rec.uid,kind='help',rel=S.Status(p,rec.factionId)}) then return false end
 b.helpAt=now;b.n=b.n+1
 return true
end
local function playerOf(u)
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);return p end
 if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do local p=l:get(i);if user(p)==u then return p end end end end
end
-- A-Life's own raid warning against this player by this faction, only when A-Life is not already preparing one
function S.Raid(p,f)
 local A=AL();local RD=A and A.RaidDirector;local P=A and A.Persistence
 if not (p and RD and type(RD.warn)=='function' and type(RD.settings)=='table' and RD.settings.enabled==true) then return false end
 if RD.state~=nil or RD.scoutRequestId~=nil then return false end
 local bucket=P and call(P.bucket,'raid',{lastHour=-1e9})
 if type(bucket)~='table' or bucket.scout~=nil then return false end
 return call(RD.warn,p,f,S.Hours())==true
end
-- A-Life's own deed (as its safehouses credit one): personal reputation, and for a good deed that faction's standing
function S.Deed(p,kind,f,uid,token)
 local A=AL();if not A then return false end
 local key=S.Key(p);local any=false
 local PR=A.PersonalRep;if type(PR)=='table' and call(PR.onDeed,kind,key,f,uid,token)==true then any=true end
 local SG=A.Standing;if kind=='answered_call' and type(SG)=='table' and call(SG.onDeed,kind,key,f,uid,token)==true then any=true end
 return any
end
-- Jeem's extension (Project A-Life - Jeem Extension, only while active) keeps its own standing per faction, shown in its
-- screens and spread as rumours; it takes other features' deeds as a 'standingDeed' event (its points: treating a wound
-- +3, a hold-up -4, 25 a step). No 'act' field: that would credit A-Life's reputation a second time (S.Deed does it).
S.JEEM={helped=8,snubbed=-2,refused=-4}
function S.Jeem(p,f,what)
 local pts=S.JEEM[what];if not pts then return false end
 local ok,C=pcall(require,'PRPGE_Compat')
 if not (ok and type(C)=='table' and C.Active and C.Active('ProjectALifeJimmy')) then return false end
 local J=type(ProjectALifeJimmy)=='table' and ProjectALifeJimmy or nil
 if not (J and type(J.emit)=='function') then return false end
 local key=type(J.playerKey)=='function' and call(J.playerKey,p) or S.Key(p)
 local x,y=where(p)
 return call(J.emit,'standingDeed',{key=key,factionId=f,points=pts,kind=pts>0 and 'gift' or 'refused',x=x,y=y})~=false
end
-- the answer to a faction mission (mission hooks). what: 'paid', 'refused' (demands), 'helped', 'snubbed' (help).
-- Returns what it did ('truce', 'warned', 'provoked', 'hostile', 'raid', 'grateful', 'sad', 'gaveup', joined by '+'),
-- also kept in the mission (vars.o, with the standing after it in vars.rel) for the PDA.
function S.Apply(u,m,what,p)
 local v=type(m)=='table' and m.vars;local f=type(v)=='table' and v.fid
 if type(f)~='string' then return nil end
 local d=S.Data();local b=S.User(d,u);local now=S.Hours();local out={}
 b.strikes=type(b.strikes)=='table' and b.strikes or {};b.snubs=type(b.snubs)=='table' and b.snubs or {}
 if what=='paid' then
  b.truce=type(b.truce)=='table' and b.truce or {};b.truce[f]=now+S.TRUCE_HOURS;b.strikes[f]=nil;out[1]='truce'
 elseif what=='refused' then
  local s=b.strikes[f];local n=(type(s)=='table' and now-(tonumber(s.h) or 0)<=S.STRIKE_KEEP) and (tonumber(s.n) or 0) or 0
  n=n+1;b.strikes[f]={n=n,h=now};S.Jeem(p,f,'refused')
  local A=AL();local R=A and A.Reputation;local st=S.Status(p,f)
  if st=='hostile' then n=math.max(n,2)
  elseif R then
   -- careful: A-Life's 'provoked' (hostile for a day); a second refusal of a neutral faction: 'attack' (hostile)
   if call(R.escalate,p,f,'provoked')==true then out[#out+1]='provoked'
   elseif n>=2 and call(R.escalate,p,f,'attack')==true then out[#out+1]='hostile' end
  end
  if n>=2 and S.Raid(p,f) then out[#out+1]='raid' end
  if #out==0 then out[1]=st=='hostile' and 'hostile' or 'warned' end
 elseif what=='helped' then
  S.Deed(p,'answered_call',f,v.uid,'prpge_help_'..tostring(m.mid));S.Jeem(p,f,'helped');b.snubs[f]=nil;out[1]='grateful'
 elseif what=='snubbed' then
  S.Deed(p,'party_fail',f,v.uid,'prpge_snub_'..tostring(m.mid));S.Jeem(p,f,'snubbed')
  local n=(tonumber(b.snubs[f]) or 0)+1;b.snubs[f]=n
  if n>=S.SNUBS then b.noask=type(b.noask)=='table' and b.noask or {};b.noask[f]=now+S.NOASK_HOURS;b.snubs[f]=nil;out[1]='gaveup' else out[1]='sad' end
 end
 v.o=table.concat(out,'+');v.rel=S.Status(p,f)
 return v.o
end
-- a hook: now if the player is online, else kept and applied when the player is next online (S.Pending)
function S.Answered(u,m,what)
 if type(m)~='table' or type(m.vars)~='table' or type(m.vars.fid)~='string' then return nil end
 local p=playerOf(u)
 if p then return S.Apply(u,m,what,p) end
 local b=S.User(S.Data(),u);b.pend=type(b.pend)=='table' and b.pend or {};b.pend[#b.pend+1]={mid=m.mid,w=what}
 return 'later'
end
function S.Pending(u,b,p)
 if type(b.pend)~='table' or #b.pend==0 then return 0 end
 local list=b.pend;b.pend={};local St=story();local n=0
 local sb=St and St.User(St.Data(),u)
 for _,e in ipairs(list) do
  for _,m in ipairs(sb and sb.list or {}) do if m.mid==e.mid then S.Apply(u,m,e.w,p);n=n+1 end end
 end
 return n
end
do
 local St=story()
 if St then
  St.HOOKS=St.HOOKS or {}
  St.HOOKS.alife_paid=function(u,m) return S.Answered(u,m,'paid') end
  St.HOOKS.alife_refused=function(u,m) return S.Answered(u,m,'refused') end
  St.HOOKS.alife_helped=function(u,m) return S.Answered(u,m,'helped') end
  St.HOOKS.alife_snubbed=function(u,m) return S.Answered(u,m,'snubbed') end
 end
end
-- the regular mail of one player
function S.Regular(u,b,w,now,p)
 local can={}
 if #w.stranger>0 then can.intro=true end
 if #w.known>0 then can.news=true;if #w.hostileF>0 then can.warn=true end end
 if #w.outlaw>0 then can.threat=true;can.trick=true end
 if #w.crook>0 and math.floor(now/24)+1>=S.DEMAND_DAY and now-(tonumber(b.demandAt) or -1e9)>=S.DEMAND_GAP then can.demand=true end
 if #w.ally>0 and math.floor(now/24)+1>=S.HELP_DAY and now-(tonumber(b.helpAt) or -1e9)>=S.HELP_GAP then can.help=true end
 local total=0;for k in pairs(can) do total=total+(S.WEIGHT[k] or 0) end
 if total<=0 then return nil end
 local order={'intro','news','warn','threat','trick','demand','help'};local r=roll()*total;local kind='intro'
 for _,k in ipairs(order) do if can[k] then r=r-(S.WEIGHT[k] or 0);kind=k;if r<0 then break end end end
 if kind=='trick' then if S.Trick(u,b,w,now,p) then return 'trick' end;kind=can.news and 'news' or can.intro and 'intro' or 'threat' end
 if kind=='demand' then if S.Demand(u,b,w,now,p) then return 'demand' end;kind=can.news and 'news' or can.intro and 'intro' or 'threat' end
 if kind=='help' then if S.Help(u,b,w,now,p) then return 'help' end;kind=can.news and 'news' or 'intro' end
 if kind=='threat' and #w.outlaw==0 then return nil end
 if kind=='intro' then S.Send(u,b,'intro',S.Pick(w.stranger,p));return 'intro' end
 if kind=='news' then S.Send(u,b,'news',S.Pick(w.known,p));return 'news' end
 if kind=='warn' then
  local f=w.hostileF[1+math.floor(roll()*#w.hostileF)%#w.hostileF]
  S.Send(u,b,'warn',S.Pick(w.known,p),{of=S.FactionName(f) or '?'});return 'warn'
 end
 if kind=='threat' then S.Send(u,b,'threat',S.Pick(w.outlaw,p));return 'threat' end
 return nil
end
-- one player, once an in-game hour: losses and blame first, then the regular mail when due
function S.Hourly(p,d,byFaction,now)
 local u=user(p);if u=='' then return nil end
 local b=S.User(d,u)
 if b.pend then S.Pending(u,b,p) end   -- answers that came due while the player was away
 local gaps=S.GAPS[S.Option()]
 if not gaps then b.ev=d.seq;return {} end   -- survivor mail off: no A-Life mail either
 local sent={}
 -- deaths: only this hour's work for the groups involved; one older than S.EVENT_HOURS (a player away) is skipped
 for _,e in ipairs(d.events) do
  if e.id>b.ev then
   b.ev=e.id
   if #sent<S.DEATH_PER_HOUR and now-(tonumber(e.h) or now)<=S.EVENT_HOURS and (e.k==u or b.contacts[e.f]) then
    local from=S.Pick(byFaction[e.f],p)
    if from then
     if e.k==u then S.Send(u,b,'blame',from,{dn=e.dn});sent[#sent+1]='blame'
     elseif b.contacts[e.f] and S.Status(p,e.f)~='hostile' then S.Send(u,b,'loss',from,{dn=e.dn});sent[#sent+1]='loss' end
    end
   end
  end
 end
 if not b.due then b.due=now+between(roll(),S.FIRST)
 elseif now>=b.due and S.budget>0 then   -- who can write is worked out only now; at most S.REGULAR_PER_HOUR players an hour
  S.budget=S.budget-1
  b.due=now+between(roll(),gaps);local k=S.Regular(u,b,S.Writers(p,b,byFaction,now),now,p);if k then sent[#sent+1]=k end
 end
 return sent
end
local function players()
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);return p and {p} or {} end
 local out={};if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do out[#out+1]=l:get(i) end end end
 return out
end
function S.Tick()
 if not S.On() then return nil end
 local d=S.Data();local now=S.Hours();S.GROUPS={}
 local byFaction=S.Scan(d,now)
 local out={};S.budget=S.REGULAR_PER_HOUR
 for _,p in ipairs(players()) do local ok,r=pcall(S.Hourly,p,d,byFaction,now);if ok then out[user(p)]=r else print('[Survivor PDA][A-Life mail] '..tostring(r)) end end
 return out
end
-- who killed an A-Life NPC (server or single player): its group will know
function S.OnDeath(z)
 if (isClient and isClient()) or not S.On() then return end
 -- an ordinary zombie stops here: the kill guard already sorted this death (its cached entry, no new engine work)
 local okK,KG=pcall(require,'PRPGE_KillGuard');local e=okK and type(KG)=='table' and KG.Note and KG.Note(z)
 if type(e)=='table' and e.kind=='zombie' then return end
 local A=AL();local I=A and A.Interop;local uid=I and call(I.uidOf,z)   -- nil for anything but an A-Life NPC
 if type(uid)~='string' then return end
 local k=nil;pcall(function() k=z:getAttackedBy() end)
 if k and instanceof and instanceof(k,'IsoPlayer') then local u=user(k);if u~='' then S.Data().kills[uid]={u=u,h=S.Hours()} end end
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(function(z) pcall(S.OnDeath,z) end) end
if Events and Events.EveryHours then Events.EveryHours.Add(function() if not (isClient and isClient()) then local ok,e=pcall(S.Tick);if not ok then print('[Survivor PDA][A-Life mail] '..tostring(e)) end end end) end
PRPGE_ALifeMailServer=S
return S
