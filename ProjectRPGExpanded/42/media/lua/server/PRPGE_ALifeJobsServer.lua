-- Survivor PDA: A-LIFE CONTRACTS (Project A-Life, only while that mod is active; never a dependency).
-- A real, living A-Life NPC of a faction that is friendly or neutral to the survivor writes on SURVIVOR.NET and asks
-- them to come (state 'invited'). The survivor travels there; in A-Life's own talk menu a SURVIVOR.NET group appears for
-- that NPC: "I got your message" -> the NPC explains the job; accepted -> 'active'. Jobs on real A-Life data:
--   supply   bring N items of a kind (a real building of that kind near them is named, A-Life POI.search);
--   resupply carry N items to a real friendly outpost and hand them to any of its people;
--   bounty   a named, living NPC of a hostile faction: done when A-Life reports his death with you as the killer;
--   clear    a real hostile outpost: done when the people it had at the start are dead (you killed at least one);
--   escort   bring one of their people home (A-Life's own walk-with follow): done when they reach home alive;
--   courier  take word to a named NPC of another friendly faction.
-- Report back to the giver -> the reward mail (money, sometimes a Mystery Box), XP and A-Life's own good deeds
-- (Standing 'finished_job', PersonalRep 'answered_call'). Bounty / clear turn the target faction against you
-- (Reputation.escalate 'attack'). The giver or the escortee dying, the giver's faction turning hostile, killing one of
-- the giver's people or the deadline: the job fails with a mail saying why (letting them down: PersonalRep 'party_fail').
-- Everything is decided here (server; single player: the same code on the player's game). A-Life is read through its
-- own records and written only through its own calls. Stored in ModData PRPGE_ALifeJobs per username.
local Mail=require 'PRPGE_MailServer'
local J={STORE='PRPGE_ALifeJobs',MODULE='PRPGEJobs',INVITE_HOURS=72,NEAR=350,FAR=3200,MEET=14,HOME=22,MAX=2,FIRST={4,14},GAP={14,40},
 TICK_MS=3000,KEEP=12,STASH_CHANCE=.90,STASH_NEAR=50,STASH_MAX=1600,
 DUE={supply=96,resupply=120,bounty=144,clear=168,escort=96,courier=96,patrol=72},
 PAY={supply=180,resupply=320,bounty=650,clear=1100,escort=520,courier=240,patrol=380},
 XP={supply=120,resupply=200,bounty=420,clear=700,escort=360,courier=160,patrol=300},
 BOX={supply=.10,resupply=.20,bounty=.45,clear=.75,escort=.40,courier=.12,patrol=.30},
 WEIGHT={supply=4,resupply=3,bounty=3,clear=2,courier=3,patrol=5},   -- 1.10.16: no escort (A-Life's walk-with does not hold), its share to the kill job
 PATROL={n={5,24},near=40,lead=30}}
-- what a giver can ask for: the item (a plain Build 42 type; a T.SAME look-alike counts too), how many, where to look
J.GOODS={
 {k='meds',t='Base.Bandage',n={2,6}},{k='meds',t='Base.Pills',n={1,3}},
 {k='meds',t='Base.Disinfectant',n={1,2}},{k='food',t='Base.TinnedBeans',n={2,6}},
 {k='food',t='Base.CannedCorn',n={2,6}},{k='ammo',t='Base.Bullets9mmBox',n={1,2}},
 {k='ammo',t='Base.ShotgunShellsBox',n={1,2}},{k='tools',t='Base.Nails',n={20,60}},
 {k='tools',t='Base.DuctTape',n={1,3}},{k='tools',t='Base.Battery',n={2,5}}}
-- 1.0.11: how much a job asks for, inside its range: the survivor's level and the trust of that group (contracts
-- done for it) - a first job for a group a new survivor just met asks for little. f in 0..1 also scales the pay.
function J.Grow(p,f)
 local lv=1;pcall(function() local st=p:getModData().RPGSkillTree;lv=tonumber(st and st.level) or 1 end)
 local u='';pcall(function() u=tostring(p:getUsername() or '') end);local b=J.User(u);local done=0
 for _,j in ipairs(b.jobs) do if j.st=='done' and j.giver and j.giver.f==f then done=done+1 end end
 local a=type(b.arch)=='table' and b.arch[f];if type(a)=='table' then done=done+(tonumber(a.done) or 0) end
 local g=math.min(1,math.max(0,(lv-1)/24)*.75+math.min(done,4)*.1)
 if done==0 then g=math.min(g,.35) end   -- strangers ask for little
 return g
end
function J.Size(p,f,range)
 local lo,hi=range[1],range[2];local g=J.Grow(p,f)
 local n=math.floor(lo+(hi-lo)*g+J.Roll()*.99*math.max(1,(hi-lo)*.15))
 return math.max(lo,math.min(hi,n)),(hi>lo) and (n-lo)/(hi-lo) or 0
end
-- where each kind of goods is found: pieces of the game's own room names -> the kind of building. The nearest such
-- building to the giver is named and tracked (medicine: pharmacy, hospital, clinic; food: supermarket, grocery, store,
-- restaurant; ammunition: police station, gun store, army surplus; tools: hardware store, warehouse, garage, factory).
J.SITES={
 meds={{'pharmac','pharmacy'},{'hospital','hospital'},{'medicalstor','clinic'},{'medical','clinic'},{'clinic','clinic'},{'dentist','clinic'}},
 food={{'gigamart','supermarket'},{'supermarket','supermarket'},{'grocer','grocery'},{'conveni','store'},{'generalstore','store'},{'deli','store'},{'bakery','store'},{'butcher','store'},{'restaurant','restaurant'},{'diner','restaurant'},{'pizza','restaurant'},{'burger','restaurant'},{'cafe','restaurant'}},
 ammo={{'police','police'},{'gunstore','gunstore'},{'gunsmith','gunstore'},{'armysurplus','army'},{'army','army'},{'hunting','gunstore'}},
 tools={{'toolstore','hardware'},{'hardware','hardware'},{'tool','hardware'},{'warehouse','warehouse'},{'storageunit','warehouse'},{'mechanic','garage'},{'garagestor','garage'},{'factory','factory'}}}
J.SITE_REACH={150,400,900}
local vars   -- the names a line needs (defined with the talk handlers)
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function serverSide() return not (isClient and isClient()) end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
local function roll() return ZombRandFloat and ZombRandFloat(0,1) or (ZombRand and ZombRand(10000)/10000) or .5 end
J.Roll=roll
local function between(a) return a[1]+math.floor((a[2]-a[1]+1)*J.Roll()) end
local function ms() return getTimestampMs and tonumber(getTimestampMs()) or 0 end
local function AL() return type(ProjectALife)=='table' and ProjectALife or nil end
local function AM() local ok,M=pcall(require,'PRPGE_ALifeMailServer');return ok and type(M)=='table' and M or nil end
local function call(f,...) if type(f)~='function' then return nil end;local ok,v,w=pcall(f,...);if ok then return v,w end end
function J.Hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
function J.Setting(k,def) local ok,v=pcall(function() return require('PRPGE_Settings').Get(k) end);if ok and v~=nil then return v end;return def end
function J.On()
 local M=AM();if not (M and M.On and M.On()) then return false end
 return J.Setting('ALifeJobsEnabled',true)~=false
end
function J.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(J.STORE) or J._mem
 if not d then J._mem={};d=J._mem end
 d.users=type(d.users)=='table' and d.users or {};d.seq=tonumber(d.seq) or 0
 return d
end
-- the survivor the contracts belong to: a mark in the survivor's own mod data (a new character has none)
function J.CharOf(p)
 local ok,md=pcall(function() return p:getModData() end);if not (ok and type(md)=='table') then return nil end
 if not md.PRPGE_JobsChar then md.PRPGE_JobsChar=tostring(math.floor(J.Hours()*100))..'-'..tostring(math.floor(J.Roll()*1000000)) end
 return md.PRPGE_JobsChar
end
function J.CheckChar(p)
 if not p then return false end
 local c=J.CharOf(p);if not c then return false end
 local b=J.User(user(p))
 if b.char==nil then b.char=c;return false end   -- contracts from before this check stay with the survivor playing now
 if b.char==c then return false end
 b.char=c;b.jobs={};b.arch=nil;b.done=0;b.next=J.Hours()+between(J.FIRST)
 return true
end
function J.User(u)
 local d=J.Data();local b=d.users[u]
 if type(b)~='table' then b={jobs={},next=J.Hours()+between(J.FIRST),done=0};d.users[u]=b end
 b.jobs=type(b.jobs)=='table' and b.jobs or {};b.done=tonumber(b.done) or 0;b.next=tonumber(b.next) or J.Hours()
 return b
end
----------------------------------------------------------------------------
-- A-Life lookups (guarded: a missing or changed function means nothing, never an error)
----------------------------------------------------------------------------
function J.Record(uid) local A=AL();local R=A and A.ActorRegistry;if not (R and uid) then return nil end;local r=call(R.read,uid);if type(r)~='table' then r=call(R.peek,uid) end;return type(r)=='table' and r or nil end
function J.Alive(r) return type(r)=='table' and r.lifecycle~='dead' and r.lifecycle~='removed' end
-- A-Life keeps for good only some people (persistent, admin-made, anchored, encounters); the others are taken out of
-- its records after 8 game hours away from every player (ALifePopulation dormant_ttl) - that is not a death.
-- Jobs prefer the people it keeps; a person taken out of the records closes a job as 'gone' (no blame, no death mail).
function J.Keeps(r)
 local m=type(r)=='table' and type(r.memory)=='table' and r.memory or nil;if not m then return false end
 local a=type(m.admin)=='table' and m.admin or nil
 if m.squadId~=nil then return false end   -- (squad members leave the records when the squad is released)
 return m.persistent==true or (a~=nil and a.persistent==true) or m.adminAnchor==true or m.encounter~=nil   -- as A-Life's expendable()
end
J.dead={}   -- uid -> true: A-Life said this person died (its death event), even after the record is gone
J.AWAY_OK={bounty=true,clear=true,escort=true,courier=true}   -- jobs that go on when A-Life lets the giver go
-- (2nd report: 'the NPC is barely ever at the meet-up spot, mostly city parking lots, bitten before the job ends')
-- A-Life's road encounters (roamers, blockades, patrols, squads) live in the streets; people who LIVE somewhere - an
-- outpost (not out on an expedition), a haven, a camp, a guard post - spawn back on their place. Read only.
local function mem(r) return type(r)=='table' and type(r.memory)=='table' and r.memory or nil end
function J.Resident(r)
 local m=mem(r);if not m then return false end
 if m.outpostId~=nil and m.outpostSquadId==nil then return true end
 return m.havenId~=nil or (m.encounter=='camp' and type(m.home)=='table') or type(m.garrisonPost)=='table' or type(m.holdPost)=='table'
end
-- a resident's home (A-Life's Havens.homeOf, without its last guess - the faction's nearest outpost - for others)
function J.Home(r)
 if not J.Resident(r) then return nil end
 local A=AL();local H=A and A.Havens;if not (H and type(H.homeOf)=='function') then return nil end
 local h=call(H.homeOf,r);if type(h)~='table' or not tonumber(h.x) or not tonumber(h.y) then return nil end
 if h.kind=='outpost' and mem(r).outpostId==nil then return nil end
 return math.floor(tonumber(h.x)),math.floor(tonumber(h.y))
end
-- where to meet: the live body; without one, a resident's home (not the street corner A-Life last put them away on)
function J.WhereHome(uid,r)
 local x,y,z,s=J.Where(uid,r)
 if not s then local hx,hy=J.Home(r);if hx then return hx,hy,z or 0,nil end end
 return x,y,z,s
end
function J.Gone(uid,r) return r==nil and not J.dead[uid] and J.kills[uid]==nil end
-- the people A-Life keeps first: only them while any can do it
local function keepersFirst(list,get) local k={};for _,x in ipairs(list) do if J.Keeps(get(x)) then k[#k+1]=x end end;if #k>0 then return k end;return list end
function J.Pos(r) local w=type(r)=='table' and r.worldPosition;if type(w)~='table' then return nil end;return tonumber(w.x),tonumber(w.y),tonumber(w.z) or 0 end
function J.Name(r) local M=AM();return (M and M.Name and M.Name(r)) or '?' end
function J.FName(f) local M=AM();return (M and M.FactionName and M.FactionName(f)) or tostring(f or '?') end
function J.Status(p,f) local M=AM();return (M and M.Status and M.Status(p,f)) or 'neutral' end
function J.Group(f) local M=AM();return (M and M.Group and M.Group(f)) or 'civilian' end
function J.Hostile(p,f) local s=J.Status(p,f);return s=='hostile' or J.Group(f)=='outlaw' end
function J.Friendly(p,f) local s=J.Status(p,f);return (s=='friendly' or s=='neutral') and J.Group(f)~='outlaw' end
function J.Place(x,y)
 local A=AL();local T=A and A.TownRegions;local d=T and call(T.at,{x=x,y=y})
 if type(d)=='table' and type(d.label)=='string' then return d.label end
 local best,bd=nil,math.huge
 if T and type(T.definitions)=='table' then for _,e in ipairs(T.definitions) do local cx,cy=(e.minX+e.maxX)/2,(e.minY+e.maxY)/2;local dd=(cx-x)*(cx-x)+(cy-y)*(cy-y);if dd<bd then best,bd=e.label,dd end end end
 return best or ''
end
-- the nearest building of a kind of goods from (x, y), from the game's room map (the whole map, loaded or not):
-- {x, y, z, site} or nil; the search widens (150, 400, 900 tiles) until one is found. Asked once per job.
function J.FindSite(x,y,need)
 local pats=J.SITES[need];if not (pats and x and y and getWorld and ArrayList) then return nil end
 for _,R in ipairs(J.SITE_REACH) do
  local best,bd=nil,math.huge
  pcall(function()
   local rooms=ArrayList.new();getWorld():getMetaGrid():getRoomsIntersecting(math.floor(x)-R,math.floor(y)-R,R*2,R*2,rooms)
   local n=math.min(rooms:size(),12000)
   for i=0,n-1 do local def=rooms:get(i)
    if def then local name=string.lower(tostring(def:getName() or ''))
     local site=nil;for _,pt in ipairs(pats) do if string.find(name,pt[1],1,true) then site=pt[2];break end end
     if site then local rx=def:getX()+math.floor((def:getW() or 2)/2);local ry=def:getY()+math.floor((def:getH() or 2)/2)
      local dd=(rx-x)*(rx-x)+(ry-y)*(ry-y);if dd<bd then bd=dd;best={x=rx,y=ry,z=def:getZ() or 0,site=site,r={x=def:getX(),y=def:getY(),w=def:getW() or 2,h=def:getH() or 2}} end end
    end
   end
  end)
  if best then return best end
 end
 return nil
end
-- the place in words in the server's language (what A-Life people say aloud); the PDA and the mails build it
-- in the reader's own language from site / town
function J.SitePlace(poi) if type(poi)~='table' then return '' end;if poi.site then return J.T('ALJ_site_'..poi.site,{})..', '..tostring(poi.town or '') end;return tostring(poi.town or '') end
-- an A-Life person's body (A-Life's own lookups) and where they really are: the body while it exists (A-Life writes
-- worldPosition only when a body is made or put away, not while it walks), else the record
function J.Shell(uid)
 local A=AL();if not (A and uid) then return nil end
 local Tk=A.Talk;local s=Tk and call(Tk.shellFor,uid)
 if not s then local W=A.Watchdog;local b=W and type(W.bindings)=='table' and W.bindings[uid] or nil;s=type(b)=='table' and b.shell or nil end
 if s then local ok,dead=pcall(function() return s:isDead() end);if not ok or dead then return nil end end
 return s
end
function J.Where(uid,r)
 local s=J.Shell(uid)
 if s then local ok,x,y,z=pcall(function() return s:getX(),s:getY(),s:getZ() end);if ok and tonumber(x) then return tonumber(x),tonumber(y),tonumber(z) or 0,s end end
 local x,y,z=J.Pos(r);return x,y,z,nil
end
-- a woman (true), a man (false) or not known (nil): the body while it is in the world, else A-Life's record and profile
function J.Fem(uid,r)
 local s=uid and J.Shell(uid)
 if s then local ok,f=pcall(function() return s:isFemale() end);if ok and type(f)=='boolean' then return f end end
 r=r or (uid and J.Record(uid));if type(r)~='table' then return nil end
 local m=type(r.memory)=='table' and r.memory or {}
 if m.female~=nil then return m.female==true or m.female=='true' end
 if type(m.body)=='table' and m.body.f~=nil then return m.body.f==1 or m.body.f==true end
 local A=AL();local C=A and A.Catalog;local pr=r.profileId and C and call(C.npc,r.profileId)
 local g=type(pr)=='table' and type(pr.general)=='table' and pr.general or nil
 if g then if g.female==true or g.female=='true' or g.nameMode=='female' then return true end;if g.female==false or g.female=='false' or g.nameMode=='male' then return false end end
 return nil
end
function J.PFem(p) if not p then return nil end;local ok,f=pcall(function() return p:isFemale() end);if ok and type(f)=='boolean' then return f end;return nil end
-- what happened to a job, for the PDA journal (game hours)
function J.Log(j,e,why) j.log=type(j.log)=='table' and j.log or {};j.log[#j.log+1]={h=J.Hours(),e=e,w=why};while #j.log>10 do table.remove(j.log,1) end end
function J.Outposts()
 local A=AL();local O=A and A.OutpostRegistry;local l=O and call(O.list);return type(l)=='table' and l or {}
end
function J.Outpost(id) for _,o in ipairs(J.Outposts()) do if type(o)=='table' and o.id==id then return o end end end
local function each(fn) local A=AL();local R=A and A.ActorRegistry;if R and type(R.each)=='function' then pcall(R.each,fn) end end
local function where(p) local ok,x,y=pcall(function() return p:getX(),p:getY() end);if ok then return tonumber(x),tonumber(y) end end
local function d2(ax,ay,bx,by) if not (ax and ay and bx and by) then return math.huge end;return (ax-bx)*(ax-bx)+(ay-by)*(ay-by) end
function J.Key(p) local M=AM();return (M and M.Key and M.Key(p)) or user(p) end
function J.Deed(p,kind,f,uid,token) local M=AM();return M and M.Deed and M.Deed(p,kind,f,uid,token) or false end
function J.Escalate(p,f,why) local A=AL();local R=A and A.Reputation;if R and type(R.escalate)=='function' then return call(R.escalate,p,f,why or 'attack') end end
function J.Say(shell,p,text) local A=AL();local S=A and A.Speech;if S and type(S.say)=='function' and shell then call(S.say,shell,text,{face=p}) end;return text end
function J.Item(t) local ok,n=pcall(function() local it=getScriptManager():FindItem(t);return it and it:getDisplayName() end);return ok and n or tostring(t):gsub('^Base%.','') end
-- a player's text through the game (single player: their language; a server: its own)
function J.T(key,vars)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if not ok or type(s)~='string' or s=='UI_PRPGE_'..key then s=key end
 return require('PRPGE_ALifeSex').Fill(s,vars)
end
----------------------------------------------------------------------------
-- Making a job: a giver near enough to travel to, a kind the world can carry, its target
----------------------------------------------------------------------------
function J.Givers(p,b)
 local px,py=where(p);if not px then return {} end
 local busy={};for _,j in ipairs(b.jobs) do if j.st=='invited' or j.st=='active' or j.st=='ready' then busy[j.giver.uid]=true end end
 local out={};local near2,far2=J.NEAR*J.NEAR,J.FAR*J.FAR
 each(function(r)
  if J.Alive(r) and r.factionId and not busy[r.uid] and J.Friendly(p,r.factionId) then
   local x,y=J.Pos(r);local dd=d2(px,py,x,y)
   if dd>=near2 and dd<=far2 then out[#out+1]=r end
  end
 end)
 local res={};for _,r in ipairs(out) do if J.Resident(r) then res[#res+1]=r end end
 if #res>0 then return res end
 return keepersFirst(out,function(r) return r end)
end
function J.Targets(p,giver,kind)
 local gx,gy=J.Pos(giver);local far2=J.wide and math.huge or J.FAR*J.FAR;local out={}
 local m1,m2=J.wide and 30*30 or 150*150,J.wide and 30*30 or 200*200
 if kind=='bounty' then
  each(function(r) if J.Alive(r) and r.factionId and r.factionId~=giver.factionId and J.Hostile(p,r.factionId) then local x,y=J.Pos(r);if d2(gx,gy,x,y)<=far2 then out[#out+1]={uid=r.uid,name=J.Name(r),f=r.factionId,x=x,y=y,r=r} end end end)
 elseif kind=='clear' or kind=='resupply' then
  local alive={};each(function(r) local m=type(r.memory)=='table' and r.memory;if J.Alive(r) and m and m.outpostId then alive[m.outpostId]=alive[m.outpostId] or {};table.insert(alive[m.outpostId],r.uid) end end)
  local home=type(giver.memory)=='table' and giver.memory.outpostId or nil
  for _,o in ipairs(J.Outposts()) do
   if type(o)=='table' and o.id and o.id~=home and alive[o.id] and o.factionId then
    local ox,oy=tonumber(o.x),tonumber(o.y)
    local ok=(kind=='clear' and (o.hostileToPlayers==true or J.Hostile(p,o.factionId))) or (kind=='resupply' and o.hostileToPlayers~=true and J.Friendly(p,o.factionId))
    if ok and d2(gx,gy,ox,oy)<=far2 then out[#out+1]={site=o.id,f=o.factionId,x=ox,y=oy,members=alive[o.id]} end
   end
  end
 elseif kind=='escort' then
  each(function(r) if J.Alive(r) and r.uid~=giver.uid and r.factionId==giver.factionId then local x,y=J.Pos(r);local dd=d2(gx,gy,x,y);if dd>=m1 and dd<=far2 then out[#out+1]={uid=r.uid,name=J.Name(r),f=r.factionId,x=x,y=y,r=r} end end end)
 elseif kind=='courier' then
  each(function(r) if J.Alive(r) and r.factionId and r.factionId~=giver.factionId and J.Friendly(p,r.factionId) then local x,y=J.Pos(r);local dd=d2(gx,gy,x,y);if dd>=m2 and dd<=far2 then out[#out+1]={uid=r.uid,name=J.Name(r),f=r.factionId,x=x,y=y,r=r} end end end)
 end
 if kind=='bounty' or kind=='escort' or kind=='courier' then
  if J.wide then out=keepersFirst(out,function(t) return t.r end)
  else local k={};for _,t in ipairs(out) do if J.Keeps(t.r) or J.Resident(t.r) then k[#k+1]=t end end;out=k
   if kind~='bounty' then local rs={};for _,t in ipairs(out) do if J.Resident(t.r) then rs[#rs+1]=t end end;if #rs>0 then out=rs end end
  end
  for _,t in ipairs(out) do t.r=nil end
 end
 return out
end
function J.Make(p,giver,kind)
 local b=J.User(user(p));local d=J.Data();d.seq=d.seq+1
 local gx,gy,gz=J.Pos(giver);do local hx,hy=J.Home(giver);if hx then gx,gy=hx,hy end end   -- (review) a resident: meet at home
 local j={id=d.seq,kind=kind,st='invited',at=J.Hours(),giver={uid=giver.uid,name=J.Name(giver),f=giver.factionId,fn=J.FName(giver.factionId),x=gx,y=gy,z=gz,place=J.Place(gx,gy),fem=J.Fem(giver.uid,giver)},pf=J.PFem(p)}
 j.home=type(giver.memory)=='table' and giver.memory.outpostId or nil
 if kind=='supply' or kind=='resupply' then
  local g=J.GOODS[1+math.floor(J.Roll()*#J.GOODS)];if g==J.GOODS[#J.GOODS+1] then g=J.GOODS[1] end
  local n,s=J.Size(p,giver.factionId,g.n);j.item={t=g.t,n=n,k=g.k};j.size=s
  if kind=='supply' then
   local h=J.FindSite(gx,gy,g.k)
   if h then j.poi={x=h.x,y=h.y,z=h.z,r=h.r,site=h.site,town=J.Place(h.x,h.y),cat=g.k} else j.poi={town=j.giver.place,cat=g.k} end
   j.poi.place=J.SitePlace(j.poi)
  end
 end
 -- 1.0.11 PATROL: put down N infected around here with the giver, then bring them home
 if kind=='patrol' then local n,s=J.Size(p,giver.factionId,J.PATROL.n);j.zn=n;j.got=0;j.size=s end
 if kind~='supply' and kind~='patrol' then
  local list=J.Targets(p,giver,kind);if #list==0 then return nil end
  local t=list[1+math.floor(J.Roll()*#list)] or list[1]
  j.target={uid=t.uid,name=t.name,f=t.f,fn=J.FName(t.f),x=t.x,y=t.y,site=t.site,place=J.Place(t.x or 0,t.y or 0),fem=t.uid and J.Fem(t.uid) or nil}
  if kind=='clear' then j.target.members=t.members;j.target.n=#t.members end
 end
 J.Log(j,'invite')
 local scale=tonumber(J.Setting('ALifeJobsReward',100)) or 100
 local sz=j.size and (.75+.5*j.size) or 1   -- 1.0.11: the pay follows the size of the ask
 j.pay=math.floor(J.PAY[kind]*sz*scale/100+.5);j.xp=math.floor(J.XP[kind]*sz*scale/100+.5);j.box=J.Roll()<J.BOX[kind]
 return j
end
function J.PickKind(p,giver)
 local pool={};local tot=0
 for k,w in pairs(J.WEIGHT) do if k=='supply' or k=='patrol' or #J.Targets(p,giver,k)>0 then pool[#pool+1]={k,w};tot=tot+w end end
 table.sort(pool,function(a,b) return a[1]<b[1] end)
 local r=J.Roll()*tot
 for _,e in ipairs(pool) do r=r-e[2];if r<=0 then return e[1] end end
 return pool[#pool] and pool[#pool][1] or 'supply'
end
----------------------------------------------------------------------------
-- Mail, state to the player
----------------------------------------------------------------------------
function J.Fields(j)
 local t=j.target or {}
 return {sys='ALifeJob',fn=j.giver.name,fac=j.giver.fn,jk=j.kind,jid=j.id,place=j.giver.place,tn=t.name,tf=t.fn,gf=j.giver.fem,tfm=t.fem,tplace=t.place or (j.poi and j.poi.place) or '',
  item=j.item and j.item.t or nil,n=j.item and j.item.n or j.zn or (t.n or 0),money=j.pay,cat=j.poi and j.poi.cat or nil,site=j.poi and j.poi.site or nil,stown=j.poi and j.poi.town or nil}
end
function J.Mail(u,j,ev,extra)
 local f=J.Fields(j);f.ev=ev;for k,v in pairs(extra or {}) do f[k]=v end
 return Mail.SystemMail(u,f)
end
function J.Player(u)
 if single() then return getSpecificPlayer and getSpecificPlayer(0) end
 if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do local q=l:get(i);if user(q)==u then return q end end end end
end
function J.View(u)
 local b=J.User(u);local out={}
 for _,j in ipairs(b.jobs) do
  local t=j.target or {}
  out[#out+1]={id=j.id,kind=j.kind,st=j.st,at=j.at,due=j.due,inv=j.inv,giver=j.giver,target=j.target and {uid=t.uid,name=t.name,fn=t.fn,x=t.x,y=t.y,place=t.place,n=t.n,left=t.left,site=t.site,fem=t.fem} or nil,pf=j.pf,
   item=j.item,poi=j.poi,pay=j.pay,xp=j.xp,box=j.box,why=j.why,got=j.got,follow=j.follow,met=j.met,log=j.log,zn=j.zn,cleared=j.cleared,hx=j.hx,hy=j.hy}
 end
 -- the factions of your contracts: how they see you now (A-Life's own standing), jobs asked, done and failed for them
 local p=J.Player(u);local fac,seen={},{}
 for _,j in ipairs(b.jobs) do
  for _,who in ipairs({j.giver,j.target or false}) do
   local f=type(who)=='table' and who.f or nil
   if f and not seen[f] then seen[f]={id=f,name=who.fn or J.FName(f),st=p and J.Status(p,f) or 'neutral',done=0,failed=0,asked=0};fac[#fac+1]=seen[f] end
   if f and who==j.giver then local e=seen[f];e.asked=e.asked+1;if j.st=='done' then e.done=e.done+1 elseif j.st=='failed' then e.failed=e.failed+1 end end
  end
 end
 for f,a in pairs(type(b.arch)=='table' and b.arch or {}) do
  if type(a)=='table' then
   if not seen[f] then seen[f]={id=f,name=a.n or J.FName(f),st=p and J.Status(p,f) or 'neutral',done=0,failed=0,asked=0};fac[#fac+1]=seen[f] end
   local e=seen[f];e.asked=e.asked+(a.asked or 0);e.done=e.done+(a.done or 0);e.failed=e.failed+(a.failed or 0)
  end
 end
 return {jobs=out,now=J.Hours(),fac=fac,done=b.done}
end
function J.Push(u) local p=J.Player(u);if not p then return end
 local a=J.View(u)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',J.MODULE,'State',a) end
 elseif sendServerCommand then sendServerCommand(p,J.MODULE,'State',a) end
end
local function open(j) return j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready' end
function J.Open(b,uid) for _,j in ipairs(b.jobs) do if open(j) and (j.giver.uid==uid) then return j end end end
function J.Count(b) local n=0;for _,j in ipairs(b.jobs) do if open(j) then n=n+1 end end;return n end
function J.Archive(b,j)
 b.arch=type(b.arch)=='table' and b.arch or {}
 local f=j.giver and j.giver.f;if not f then return end
 local e=b.arch[f];if type(e)~='table' then e={n=j.giver.fn,asked=0,done=0,failed=0};b.arch[f]=e end
 e.asked=e.asked+1;if j.st=='done' then e.done=e.done+1 elseif j.st=='failed' then e.failed=e.failed+1 end
end
local function trim(b) while #b.jobs>J.KEEP do local i=nil;for k,j in ipairs(b.jobs) do if not open(j) then i=k;break end end;if not i then break end;J.Archive(b,b.jobs[i]);table.remove(b.jobs,i) end end
----------------------------------------------------------------------------
-- The invitation (hourly), and what ends a job
----------------------------------------------------------------------------
function J.Invite(p,b,now)
 if J.Count(b)>=J.MAX then return nil end
 for _,j in ipairs(b.jobs) do if j.st=='invited' or j.st=='offered' then return nil end end
 local gs=J.Givers(p,b);if #gs==0 then return nil end
 local giver=gs[1+math.floor(J.Roll()*#gs)] or gs[1]
 local kind=J.PickKind(p,giver);local j=J.Make(p,giver,kind);if not j then return nil end
 j.inv=now+J.INVITE_HOURS;b.jobs[#b.jobs+1]=j;trim(b)
 J.Mail(user(p),j,'invite');return j
end
function J.Fail(u,j,why,p)
 if not open(j) then return end
 local was=j.st;j.st=why=='gone' and 'lapsed' or 'failed';j.why=why;J.Log(j,'fail',why)   -- gone: nobody's fault
 if was~='invited' and was~='offered' then
  J.Mail(u,j,'fail_'..why)
  p=p or J.Player(u)
  if p and (why=='late' or why=='hostile') then J.Deed(p,'party_fail',j.giver.f,j.giver.uid,'prpgej:'..j.id..':fail') end
 end
end
function J.Hourly()
 if not (serverSide() and J.On()) then return end
 local now=J.Hours();local d=J.Data()
 local online={};if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then online[user(p)]=p end
 elseif getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do local q=l:get(i);if q then online[user(q)]=q end end end end
 for u,p in pairs(online) do
  local changed=J.CheckChar(p);local b=J.User(u)
  for _,j in ipairs(b.jobs) do
   if (j.st=='invited' or j.st=='offered') and now>(tonumber(j.inv) or now) then j.st='lapsed';J.Log(j,'lapse');changed=true end
   if (j.st=='active') and now>(tonumber(j.due) or now) then J.Fail(u,j,'late',p);changed=true end
  end
  local freq=tonumber(J.Setting('ALifeJobsFrequency',2)) or 2
  if freq>0 and now>=b.next then
   if J.Invite(p,b,now) then changed=true end
   local gap={J.GAP[1]*(freq==1 and 1.8 or freq==3 and .55 or 1),J.GAP[2]*(freq==1 and 1.8 or freq==3 and .55 or 1)}
   b.next=now+gap[1]+(gap[2]-gap[1])*J.Roll()
  end
  if changed then J.Push(u) end
 end
end
-- A-Life people speak when the survivor comes near (A-Life's own speech bubble): the giver about the job as it stands
-- (the message you got, the job, the report, thanks after it, the let-down after a failure), the one to bring home or
-- to carry word to, the bounty when he sees you. One line per state of the job, again after you went away (40+ tiles)
-- and came back, never more often than every 90 real seconds for a job.
J.GREET_NEAR=11;J.GREET_AWAY=40;J.GREET_GAP=90000
function J.Greet(p,j,shell,who)
 if not (p and shell) then return end
 local px,py=where(p);local ok,sx,sy=pcall(function() return shell:getX(),shell:getY() end);if not (ok and px and sx) then return end
 local dd=d2(px,py,sx,sy);local k=who..'_'..j.st
 j.gaway=type(j.gaway)=='table' and j.gaway or {}
 if dd>J.GREET_AWAY*J.GREET_AWAY then j.gaway[who]=true;return end
 if dd>J.GREET_NEAR*J.GREET_NEAR then return end
 local t=ms();if j.gat and t>=j.gat and t-j.gat<J.GREET_GAP then return end
 if j.gsaid==k and not j.gaway[who] then return end
 local key
 if who=='giver' then
  if j.st=='failed' then key='ALJB_failed' elseif j.st=='done' then key='ALJB_done' elseif j.st=='active' then key='ALJB_active_'..j.kind else key='ALJB_'..j.st end
 else
  if j.st~='active' then return end
  if j.kind=='escort' then key=j.follow and 'ALJB_t_escort_go' or 'ALJB_t_escort' elseif j.kind=='courier' then key='ALJB_t_courier' elseif j.kind=='bounty' then key='ALJB_t_bounty' else return end
 end
 j.gsaid=k;j.gat=t;j.gaway[who]=nil;if who=='giver' and (j.st=='done' or j.st=='failed') then j.greet=j.st end
 J.Say(shell,p,J.T(key,vars(j)))
 return key
end
-- every few real seconds, only for survivors with an open job: where the people are, who died, who is home
function J.Track()
 if not (serverSide() and J.On()) then return end
 local d=J.Data()
 for u,b in pairs(d.users) do
  local p=nil;local changed=false
  for _,j in ipairs(b.jobs) do
   if open(j) then
    p=p or J.Player(u)
    if p and J.CheckChar(p) then J.Push(u);break end
    if p and (j.kind=='escort' or j.kind=='defend') and j.st~='ready' then J.ToKill(p,j);changed=true end   -- 1.10.16
    if p then
     local g=J.Record(j.giver.uid)
     local away=J.Gone(j.giver.uid,g) and J.AWAY_OK[j.kind]==true and (j.st=='active' or j.st=='ready')
     if away and not j.away then j.away=true;J.Log(j,'away');changed=true end
     if J.Gone(j.giver.uid,g) and not away then J.Fail(u,j,'gone',p);changed=true
     elseif not away and not J.Alive(g) then J.Fail(u,j,'giverdead',p);changed=true
     elseif j.st~='invited' and j.st~='offered' and J.Hostile(p,j.giver.f) then J.Fail(u,j,'hostile',p);changed=true
     else
      if away and j.st=='ready' then J.Pay(p,j);changed=true end
      local x,y,z,gs=J.WhereHome(j.giver.uid,g);if x and (math.abs(x-(j.giver.x or 0))>3 or math.abs(y-(j.giver.y or 0))>3) then j.giver.x,j.giver.y,j.giver.z=x,y,z;changed=true end
      if gs then local ok,f=pcall(function() return gs:isFemale() end);if ok and type(f)=='boolean' and f~=j.giver.fem then j.giver.fem=f;changed=true end end   -- the body is the truth
      if j.pf==nil then j.pf=J.PFem(p) end
      J.Greet(p,j,gs,'giver')
      if j.st=='active' and j.kind=='supply' and type(j.stash)=='table' and j.stash.ok and not j.stash.at then local okS,put=pcall(J.Stash,p,j);if okS and put then changed=true end end
      if j.st=='active' and j.kind=='patrol' then if J.Patrol(p,j,gs) then changed=true end end
      if j.st=='active' and j.target then
       local t=j.target
       if t.uid then
        local r=J.Record(t.uid)
        if not J.Alive(r) then
         if j.kind=='bounty' then local k=J.Killer(t.uid);if k==u then j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');changed=true elseif J.Gone(t.uid,r) then J.Fail(u,j,'gone',p);changed=true elseif k~=nil or r==nil or r.lifecycle=='dead' then J.Fail(u,j,'other',p);changed=true end
         elseif J.Gone(t.uid,r) then J.Fail(u,j,'gone',p);changed=true
         else J.Fail(u,j,j.kind=='escort' and 'escortdead' or 'targetdead',p);changed=true end
        else
         local tx,ty,tz,ts=J.Where(t.uid,r);if tx and (math.abs(tx-(t.x or 0))>3 or math.abs(ty-(t.y or 0))>3) then t.x,t.y=tx,ty;changed=true end
         if ts then local ok,f=pcall(function() return ts:isFemale() end);if ok and type(f)=='boolean' and f~=t.fem then t.fem=f;changed=true end end
         J.Greet(p,j,ts,'target')
         if j.kind=='escort' and j.follow then
          local hx,hy=j.giver.x,j.giver.y;local o=j.home and J.Outpost(j.home);if o then hx,hy=tonumber(o.x) or hx,tonumber(o.y) or hy end
          if hx and (j.hx~=hx or j.hy~=hy) then j.hx,j.hy=hx,hy;changed=true end
          do local tw=getTimestampMs and getTimestampMs() or 0;local px,py=where(p)
           if ts and px and (not j.fwAt or tw<j.fwAt or tw-j.fwAt>=45000) and d2(px,py,tx,ty)<=60*60 then j.fwAt=tw;pcall(J.Follow,p,r,ts) end end   -- A-Life's walk lasts 1 game hour
          if d2(tx,ty,hx,hy)<=J.HOME*J.HOME then j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');changed=true end
         end
        end
       elseif j.kind=='clear' and type(t.members)=='table' then
        local left,mine=0,0
        for _,uid in ipairs(t.members) do local r=J.Record(uid);if J.Alive(r) then left=left+1 elseif J.Killer(uid)==u then mine=mine+1 end end
        if left~=t.left then t.left=left;changed=true end
        t.mine=math.max(tonumber(t.mine) or 0,mine)
        if left==0 then if (t.mine or 0)>0 then j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready') else J.Fail(u,j,'other',p) end;changed=true end
       end
      end
     end
    end
   elseif (j.st=='done' or j.st=='failed') and j.greet~=j.st and type(j.log)=='table' and j.log[#j.log] and J.Hours()-(tonumber(j.log[#j.log].h) or 0)<240 then
    -- a finished job: the giver remembers you (one line when you come by again, for 10 game days)
    p=p or J.Player(u);if p then local _,_,_,gs=J.Where(j.giver.uid,J.Record(j.giver.uid));J.Greet(p,j,gs,'giver') end
   end
  end
  if changed then J.Push(u) end
 end
end
-- The supplies a giver sent you to look for: once the survivor is within STASH_NEAR tiles of the named building, the
-- goods are put into one container of its room (any furniture, shelf, box, counter...; a container nobody opened yet
-- keeps its own loot as well), or on its floor when the room has none. Once per job; squares not loaded yet: later.
-- Single player: the same code on the player's game; a server sends what it put into an opened container.
function J.Stash(p,j)
 local P=j.poi;local S=j.stash;if not (P and P.x and S) then return false end
 local px,py=where(p);if not px or d2(px,py,P.x,P.y)>J.STASH_NEAR*J.STASH_NEAR then return false end
 local now=ms();if S.try and now>=S.try and now-S.try<15000 then return false end;S.try=now
 local cell=getCell and getCell();if not cell then return false end
 local r=type(P.r)=='table' and P.r or {x=P.x-6,y=P.y-6,w=13,h=13};local z=tonumber(P.z) or 0
 local w,h=math.max(1,math.floor(tonumber(r.w) or 1)),math.max(1,math.floor(tonumber(r.h) or 1))
 if w*h>J.STASH_MAX then local f=math.sqrt(J.STASH_MAX/(w*h));local cx,cy=P.x,P.y;w,h=math.max(1,math.floor(w*f)),math.max(1,math.floor(h*f));r={x=math.floor(cx-w/2),y=math.floor(cy-h/2)} end
 local boxes,floor,missing={},{},0
 for x=r.x,r.x+w-1 do for y=r.y,r.y+h-1 do
  local sq=cell:getGridSquare(x,y,z)
  if not sq then missing=missing+1
  else
   floor[#floor+1]=sq
   local objs=sq:getObjects()
   for i=0,objs:size()-1 do local o=objs:get(i)
    if o and not (instanceof and (instanceof(o,'IsoWorldInventoryObject') or instanceof(o,'IsoDeadBody') or instanceof(o,'IsoPlayer'))) then
     local n=o:getContainerCount() or 0
     for k=0,n-1 do local c=o:getContainerByIndex(k);if c then boxes[#boxes+1]=c end end
    end
   end
  end
 end end
 local t=j.item and j.item.t;local n=math.max(1,math.floor(tonumber(j.item and j.item.n) or 1));if not t then return false end
 local mp=isServer and isServer()
 if #boxes>0 then
  local c=boxes[1+math.floor(J.Roll()*#boxes)] or boxes[1]
  local opened=c:isExplored()
  for _=1,n do local it=c:AddItem(t);if it and mp and opened and sendAddItemToContainer then sendAddItemToContainer(c,it) end end
  S.how='box'
 elseif missing==0 and #floor>0 then
  local sq=floor[1+math.floor(J.Roll()*#floor)] or floor[1]
  for _=1,n do sq:AddWorldInventoryItem(t,J.Roll()*.8+.1,J.Roll()*.8+.1,0) end
  S.how='floor'
 else return false end
 S.at=J.Hours();S.try=nil;return true
end
-- who killed an A-Life NPC: A-Life's own death event (killer), else our mail module's record of it
J.kills={}
function J.Killer(uid)
 local e=J.kills[uid];if e then return e end
 local M=AM();local k=M and M.Data and M.Data().kills and M.Data().kills[uid];return type(k)=='table' and k.u or nil
end
function J.OnNpcDied(body,uid,killer)
 if not serverSide() or type(uid)~='string' then return end
 local u=nil;if killer and instanceof and instanceof(killer,'IsoPlayer') then u=user(killer) end
 if u and u~='' then J.kills[uid]=u end
 J.dead[uid]=true
 -- one of a giver's people killed by the survivor working for them: that job is over, their faction will know
 if not (u and J.On()) then return end
 local r=J.Record(uid);local f=r and r.factionId;if not f then return end
 local b=J.User(u);local p=J.Player(u)
 for _,j in ipairs(b.jobs) do
  if open(j) and j.st~='invited' and j.giver.f==f and not (j.target and j.target.f==f and j.kind~='escort') then
   if j.kind=='escort' and j.target and j.target.uid==uid then J.Fail(u,j,'escortdead',p) else J.Fail(u,j,'betrayed',p) end
   if p then J.Escalate(p,f,'attack') end
  end
 end
 J.Push(u)
end
----------------------------------------------------------------------------
-- In person: A-Life's talk menu (the handlers are registered in Talk.choiceHandlers; the choices in shared/PRPGE_ALifeJobsTalk)
----------------------------------------------------------------------------
vars=function(j) local t=j.target or {};return {_N=j.giver.fem,_T=t.fem,_P=j.pf,NAME=j.giver.name,GROUP=j.giver.fn,TARGET=t.name or '',TGROUP=t.fn or '',PLACE=t.place or (j.poi and j.poi.place) or j.giver.place or '',ITEM=j.item and J.Item(j.item.t) or '',N=(j.item and j.item.n) or j.zn or (t.n or ''),LEFT=tostring(math.max(0,(tonumber(j.zn) or 0)-(tonumber(j.got) or 0))),MONEY='$'..tostring(j.pay or 0),DAYS=tostring(math.max(1,math.floor((J.DUE[j.kind] or 96)/24)))} end
function J.Brief(j)
 if j.kind=='patrol' then local s=J.T('ALJS_brief_patrol_'..tostring(J.Group(j.giver.f)),vars(j));if not s:find('ALJS_brief_patrol_',1,true) then return s end end
 return J.T('ALJS_brief_'..j.kind,vars(j))
end
J.H={}
-- "I got your message."
function J.H.MEET(record,shell,p)
 local b=J.User(user(p));local j=J.Open(b,record.uid)
 if not j then return J.Say(shell,p,J.T('ALJS_nojob',{})),'answered' end
 if j.st=='invited' or j.st=='offered' then if j.st=='invited' then J.Log(j,'meet') end;j.st='offered';j.met=true;J.Push(user(p));return J.Say(shell,p,J.T('ALJS_meet',vars(j))..' '..J.Brief(j)),'answered' end
 return J.Say(shell,p,J.T('ALJS_already',vars(j))),'answered'
end
function J.H.ACCEPT(record,shell,p)
 local u=user(p);local b=J.User(u);local j=J.Open(b,record.uid)
 if not (j and (j.st=='offered' or j.st=='invited')) then return J.Say(shell,p,J.T('ALJS_nojob',{})),'answered' end
 if J.Hostile(p,j.giver.f) then return J.Say(shell,p,J.T('ALJS_distrust',vars(j))),'answered' end
 j.st='active';j.met=true;j.due=J.Hours()+(J.DUE[j.kind] or 96);J.Log(j,'accept')
 -- supplies: the goods are really there (90 %), put in a container of the named building when the survivor comes near
 if j.kind=='supply' and j.poi and j.poi.x then j.stash={ok=J.Roll()<J.STASH_CHANCE} end
 if j.kind=='patrol' then
  local o=j.home and J.Outpost(j.home);j.hx,j.hy=(o and tonumber(o.x)) or j.giver.x,(o and tonumber(o.y)) or j.giver.y
  j.got=0;j.kb=nil;j.follow=nil   -- 1.10.16: a kill job, nobody follows
 end
 J.Mail(u,j,'accept');J.Push(u)
 return J.Say(shell,p,J.T('ALJS_accept_'..j.kind,vars(j))),'answered'
end
function J.H.DECLINE(record,shell,p)
 local u=user(p);local b=J.User(u);local j=J.Open(b,record.uid)
 if j and (j.st=='offered' or j.st=='invited') then j.st='declined';J.Log(j,'decline');J.Push(u);return J.Say(shell,p,J.T('ALJS_decline',vars(j))),'answered' end
 return J.Say(shell,p,J.T('ALJS_nojob',{})),'answered'
end
function J.H.ABOUT(record,shell,p)
 local b=J.User(user(p));local j=J.Open(b,record.uid)
 if not j then return J.Say(shell,p,J.T('ALJS_nojob',{})),'answered' end
 if j.st=='ready' then return J.H.DONE(record,shell,p) end
 return J.Say(shell,p,J.T('ALJS_about_'..j.kind,vars(j))),'answered'
end
-- the reward: a mail from the giver (money and maybe a Mystery Box to claim), XP, A-Life's own good deeds
function J.Pay(p,j)
 local u=user(p);j.st='done';J.Log(j,'paid');local b=J.User(u);b.done=b.done+1
 local gift={};local m=math.max(0,math.floor(j.pay or 0))
 if m>=100 then gift[#gift+1]={t='Base.MoneyBundle',n=math.floor(m/100)} end
 if m-math.floor(m/100)*100>0 then gift[#gift+1]={t='Base.Money',n=m-math.floor(m/100)*100} end
 if j.box then gift[#gift+1]={t=(j.kind=='clear' or j.kind=='bounty') and 'RPGSkillTree.Randombox_Rare' or 'RPGSkillTree.Randombox_Normal',n=1} end
 J.Mail(u,j,'paid',{gift=#gift>0 and gift or nil})
 local okC,Commands=pcall(require,'RPG_Server_Commands');if okC and type(Commands)=='table' and Commands.GiveXP and (j.xp or 0)>0 then pcall(Commands.GiveXP,p,j.xp) end
 J.Deed(p,'answered_call',j.giver.f,j.giver.uid,'prpgej:'..j.id..':call')
 local A=AL();local SG=A and A.Standing;if SG and type(SG.onDeed)=='function' then call(SG.onDeed,'finished_job',J.Key(p),j.giver.f,j.giver.uid,'prpgej:'..j.id..':job') end
 if (j.kind=='bounty' or j.kind=='clear') and j.target and j.target.f then J.Escalate(p,j.target.f,'attack') end
 J.Push(u)
end
function J.H.DONE(record,shell,p)
 local b=J.User(user(p));local j=J.Open(b,record.uid)
 if not j then return J.Say(shell,p,J.T('ALJS_nojob',{})),'answered' end
 if j.st~='ready' then return J.Say(shell,p,J.T('ALJS_notyet_'..j.kind,vars(j))),'answered' end
 J.Pay(p,j);return J.Say(shell,p,J.T('ALJS_paid_'..j.kind,vars(j))),'answered'
end
-- "I have your supplies." to the giver (supply) or to anyone of the outpost (resupply)
function J.H.HANDIN(record,shell,p)
 local u=user(p);local b=J.User(u)
 local j=nil
 for _,x in ipairs(b.jobs) do
  if x.st=='active' and x.item and ((x.kind=='supply' and x.giver.uid==record.uid) or (x.kind=='resupply' and x.target and type(record.memory)=='table' and record.memory.outpostId==x.target.site)) then j=x;break end
 end
 if not j then return J.Say(shell,p,J.T('ALJS_nothing',{})),'answered' end
 local okT,TS=pcall(require,'PRPGE_TradersServer')
 local have=okT and TS.Count and TS.Count(p,j.item.t) or 0
 local need=j.item.n-(tonumber(j.got) or 0)
 if have<=0 then return J.Say(shell,p,J.T('ALJS_short',{N=need,ITEM=J.Item(j.item.t)})),'answered' end
 local give=math.min(have,need)
 if not (TS.Take and TS.Take(p,j.item.t,give)) then return J.Say(shell,p,J.T('ALJS_short',{N=need,ITEM=J.Item(j.item.t)})),'answered' end
 j.got=(tonumber(j.got) or 0)+give
 if j.got<j.item.n then J.Push(u);return J.Say(shell,p,J.T('ALJS_more',{N=j.item.n-j.got,ITEM=J.Item(j.item.t)})),'answered' end
 if j.kind=='supply' then J.Pay(p,j);return J.Say(shell,p,J.T('ALJS_paid_supply',vars(j))),'answered' end
 j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');J.Push(u)
 return J.Say(shell,p,J.T('ALJS_received',vars(j))),'answered'
end
-- "Your people sent me. Come with me." to the one to bring home (A-Life's own walk-with: they follow for a while)
function J.H.ESCORT(record,shell,p)
 local u=user(p);local b=J.User(u)
 for _,j in ipairs(b.jobs) do
  if j.st=='active' and j.kind=='escort' and j.target and j.target.uid==record.uid then
   local A=AL();local Tk=A and A.Talk
   local ok,txt=false,nil;if Tk and type(Tk.walkWith)=='function' then ok,txt=call(Tk.walkWith,p,{record=record,shell=shell},'WALK_WITH_ME') end
   if ok then j.follow=true;J.Push(u);return J.Say(shell,p,J.T('ALJS_escort_go',vars(j))),'answered' end
   return J.Say(shell,p,J.T('ALJS_escort_wait',vars(j))),'answered'
  end
 end
 return J.Say(shell,p,J.T('ALJS_nothing',{})),'answered'
end
-- 1.0.11 PATROL: the giver walks with you (A-Life's own walk-with: true when it took)
function J.Follow(p,record,shell)
 local A=AL();local Tk=A and A.Talk;if not (Tk and type(Tk.walkWith)=='function' and record) then return false end
 local ok=call(Tk.walkWith,p,{record=record,shell=shell},'WALK_WITH_ME');return ok==true
end
-- your real kills (PRPGE_KillGuard) count while the giver is within PATROL.near tiles of you; then home
function J.Patrol(p,j,gs)
 local ok,K=pcall(require,'PRPGE_KillGuard');local real=ok and type(K)=='table' and K.RealKills and K.RealKills(p) or nil
 if type(real)~='number' then return false end
 local before=tonumber(j.kb);j.kb=real;local changed=false
 local px,py=where(p);local gx,gy=nil,nil
 if gs then local okP,x,y=pcall(function() return gs:getX(),gs:getY() end);if okP then gx,gy=tonumber(x),tonumber(y) end end
 local with=true   -- 1.10.16 (player request): every real kill counts, wherever it is
 if not j.cleared and before and real>before and with then
  j.got=math.min(tonumber(j.zn) or 1,(tonumber(j.got) or 0)+(real-before));changed=true
  if j.got>=(tonumber(j.zn) or 1) then j.cleared=true;J.Log(j,'cleared');if gs then J.Say(gs,p,J.T('ALJS_patrol_cleared',vars(j))) end end
 end
 if j.cleared then   -- 1.10.16: ready at once, the giver pays when you talk to them again
  j.st='ready';J.Log(j,'ready');J.Mail(user(p),j,'ready');changed=true
 end
 return changed
end
-- 1.10.16: an open escort / defend job becomes a kill job (nobody follows, no wave comes); its pay is kept
function J.ToKill(p,j)
 local n,s=J.Size(p,j.giver and j.giver.f,J.PATROL.n)
 j.kind='patrol';j.zn=n;j.got=0;j.kb=nil;j.cleared=nil;j.follow=nil;j.target=nil;j.poi=nil;j.wv=nil;j.stash=nil;j.size=j.size or s
 local o=j.home and J.Outpost(j.home);j.hx,j.hy=(o and tonumber(o.x)) or j.giver.x,(o and tonumber(o.y)) or j.giver.y
end
-- "Stay close, let us clear the area": the giver of a patrol follows again
function J.H.FOLLOW(record,shell,p)
 local u=user(p);local b=J.User(u)
 for _,j in ipairs(b.jobs) do
  if j.st=='active' and j.kind=='patrol' and j.giver.uid==record.uid then
   if J.Follow(p,record,shell) then j.follow=true;J.Push(u);return J.Say(shell,p,J.T('ALJS_patrol_go',vars(j))),'answered' end
   return J.Say(shell,p,J.T('ALJS_patrol_wait',vars(j))),'answered'
  end
 end
 return J.Say(shell,p,J.T('ALJS_nothing',{})),'answered'
end
-- "I bring word from ..." to the courier's addressee
function J.H.COURIER(record,shell,p)
 local u=user(p);local b=J.User(u)
 for _,j in ipairs(b.jobs) do
  if j.st=='active' and j.kind=='courier' and j.target and j.target.uid==record.uid then
   j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');J.Push(u)
   if record.factionId then J.Deed(p,'answered_call',record.factionId,record.uid,'prpgej:'..j.id..':word') end
   return J.Say(shell,p,J.T('ALJS_courier_got',vars(j))),'answered'
  end
 end
 return J.Say(shell,p,J.T('ALJS_nothing',{})),'answered'
end
-- "Got any work for me?" (no mail needed: a job on the spot from a friendly NPC)
function J.H.WORK(record,shell,p)
 local u=user(p);local b=J.User(u)
 if not (record.factionId and J.Friendly(p,record.factionId)) then return J.Say(shell,p,J.T('ALJS_distrust',{NAME=J.Name(record)})),'answered' end
 if J.Open(b,record.uid) then return J.H.ABOUT(record,shell,p) end
 if J.Count(b)>=J.MAX then return J.Say(shell,p,J.T('ALJS_busy',{})),'answered' end
 local j=J.Make(p,record,J.PickKind(p,record));if not j then return J.Say(shell,p,J.T('ALJS_nowork',{})),'answered' end
 j.st='offered';j.met=true;J.Log(j,'meet');j.inv=J.Hours()+6;b.jobs[#b.jobs+1]=j;trim(b);J.Push(u)
 return J.Say(shell,p,J.Brief(j)),'answered'
end
J.CHOICES={MEET='PRPGEJ_MEET',ACCEPT='PRPGEJ_ACCEPT',DECLINE='PRPGEJ_DECLINE',ABOUT='PRPGEJ_ABOUT',DONE='PRPGEJ_DONE',HANDIN='PRPGEJ_HANDIN',ESCORT='PRPGEJ_ESCORT',COURIER='PRPGEJ_COURIER',WORK='PRPGEJ_WORK',FOLLOW='PRPGEJ_FOLLOW'}
function J.Hook()
 if J.hooked then return true end
 local A=AL();local Tk=A and A.Talk;if not (Tk and type(Tk.choiceHandlers)=='table') then return false end
 for k,id in pairs(J.CHOICES) do
  local fn=J.H[k]
  Tk.choiceHandlers[id]=function(record,shell,player,...)
   if not (J.On() and type(record)=='table' and player) then return nil end
   local ok,text,why=pcall(fn,record,shell,player,...)
   if not ok then print('[Survivor PDA][A-Life contracts] '..tostring(text));return nil end
   return text,why
  end
 end
 -- A-Life's own death event (it creates the event when it loads, maybe after this file)
 if Events and Events.ProjectALife_NpcDied and not J.diedHooked then J.diedHooked=true;Events.ProjectALife_NpcDied.Add(function(body,uid,killer) pcall(J.OnNpcDied,body,uid,killer) end) end
 J.hooked=true;return true
end
----------------------------------------------------------------------------
-- The player's game asks for its jobs (and on login)
----------------------------------------------------------------------------
function J.Handle(p,command,args)
 if not p or not serverSide() then return end
 if command=='Sync' then J.CheckChar(p);J.Push(user(p)) end
 if command=='Drop' and type(args)=='table' then
  local b=J.User(user(p))
  for _,j in ipairs(b.jobs) do if j.id==tonumber(args.id) and open(j) then
   if j.st=='active' or j.st=='ready' then J.Fail(user(p),j,'dropped',p) else j.st='declined';J.Log(j,'decline') end
  end end
  J.Push(user(p))
 end
 -- the PDA's clean-up: finished contracts out of the list (what = 'done', 'failed' = failed / missed / declined, or
 -- 'closed' = both); faction counts are kept in the archive
 if command=='Clean' and type(args)=='table' then
  local b=J.User(user(p));local w=tostring(args.what or 'closed');local keep={}
  for _,j in ipairs(b.jobs) do
   local hit=not open(j) and (w=='closed' or (w=='done' and j.st=='done') or (w=='failed' and j.st~='done'))
   if hit then J.Archive(b,j) else keep[#keep+1]=j end
  end
  b.jobs=keep;J.Push(user(p))
 end
end
if Events then
 if Events.OnClientCommand then Events.OnClientCommand.Add(function(m,c,p,a) if m==J.MODULE then pcall(J.Handle,p,c,a) end end) end
 if Events.EveryHours then Events.EveryHours.Add(function() if serverSide() then local ok,e=pcall(J.Hourly);if not ok then print('[Survivor PDA][A-Life contracts] '..tostring(e)) end end end) end
end
if serverSide() then
 local last=0
 require('PRPGE_Tick').Add(function()
  if not J.hooked then pcall(J.Hook) end
  local t=ms();if t>=last and t-last<J.TICK_MS then return end;last=t
  local ok,e=pcall(J.Track);if not ok then print('[Survivor PDA][A-Life contracts] '..tostring(e)) end
 end,30,'ALifeJobs')
end
----------------------------------------------------------------------------
-- Admin test (admin panel > A-LIFE): an invitation now for the chosen survivor, of the chosen kind (or any), from the
-- nearest friendly A-Life NPC (or any within reach); the whole job runs as usual from the mail on. And a clean slate.
----------------------------------------------------------------------------
J.KINDS={'supply','resupply','bounty','clear','escort','courier','patrol'}
function J.Test(tp,kind,near)
 if not J.On() then return 'ALJT_off' end
 local u=user(tp);local b=J.User(u)
 if J.Count(b)>=J.MAX then return 'ALJT_full' end
 local px,py=where(tp);if not px then return 'ALJT_nogiver' end
 local busy={};for _,j in ipairs(b.jobs) do if open(j) then busy[j.giver.uid]=true end end
 local list={};local far2=(J.FAR*2)*(J.FAR*2)
 each(function(r) if J.Alive(r) and r.factionId and not busy[r.uid] and J.Friendly(tp,r.factionId) then local x,y=J.Pos(r);local dd=d2(px,py,x,y);if dd<=far2 then list[#list+1]={r=r,d=dd} end end end)
 if #list==0 then return 'ALJT_nogiver' end
 table.sort(list,function(a,c) return a.d<c.d end)
 if not near then for i=#list,2,-1 do local r=1+math.floor(J.Roll()*i);list[i],list[r]=list[r],list[i] end end
 local k0=kind;local valid=false;for _,x in ipairs(J.KINDS) do if x==k0 then valid=true end end
 -- the wanted kind from the first person who can give it (the nearest first when asked); targets anywhere on the map
 local j,k=nil,nil;J.wide=true
 local ok,err=pcall(function()
  for _,e in ipairs(list) do
   k=valid and k0 or J.PickKind(tp,e.r);j=J.Make(tp,e.r,k)
   if j then break end
  end
 end)
 J.wide=false
 if not ok then print('[Survivor PDA][A-Life contracts] admin test: '..tostring(err));return 'ALJT_nogiver' end
 if not j and valid then return 'ALJT_no_'..k0 end
 if not j then return 'ALJT_nogiver' end
 j.inv=J.Hours()+J.INVITE_HOURS;b.jobs[#b.jobs+1]=j;trim(b)
 J.Mail(u,j,'invite');J.Push(u)
 print('[Survivor PDA][A-Life contracts] admin test: '..k..' from '..tostring(j.giver.name)..' for '..u)
 return nil
end
function J.Clear(tp) local b=J.User(user(tp));b.jobs={};b.next=J.Hours()+between(J.FIRST);J.Push(user(tp));return nil end
-- the admin test actions (the admin is checked by PRPGE_AdminServer); added at load and again at game start
function J.AdminActions(AS)
 if type(AS)~='table' then local okA,M=pcall(require,'PRPGE_AdminServer');AS=okA and M or nil end
 if type(AS)~='table' or type(AS.ACTIONS)~='table' then return false end
 AS.ACTIONS.ALifeJob=function(p,tp,args) return J.Test(tp,type(args)=='table' and args.kind or nil,type(args)=='table' and args.near==true) end
 AS.ACTIONS.ALifeJobClear=function(p,tp,args) return J.Clear(tp) end
 return true
end
J.AdminActions()
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(function() J.kills={};J.dead={};J._mem=nil;J.AdminActions() end) end   -- a new game: nothing of the last one
 if Events.OnServerStarted then Events.OnServerStarted.Add(function() J.AdminActions() end) end
end
----------------------------------------------------------------------------
-- (1.0.12 A-Life reports, every contract) meeting people. A-Life makes a body for a person only when a player comes
-- within 60 tiles, out of sight and away from every player (30 tiles for someone on the road, 12 for someone
-- stationed at a place): a survivor standing on the marker keeps them from showing up. Every step that needs a
-- person is followed here (j.mt): live / far / coming / close, and after a wait without a body a radio call does what
-- the talk would (MEET, ACCEPT, DONE, HANDIN, COURIER; never for walking or fighting with them).
----------------------------------------------------------------------------
J.MEET_REACH=60;J.RADIO_NEAR=90;J.RADIO_WAIT=45000;J.KEEP_ROAD=30;J.KEEP_POST=12
local RADIO_AT={invited='MEET',offered='ACCEPT',ready='DONE'}
-- A-Life's own rule for people who keep a place (read only), else the same fields
function J.Stationed(r)
 local A=AL();local Pop=A and A.Population
 if Pop and type(Pop.stationed)=='function' then local ok,v=pcall(Pop.stationed,r);if ok and type(v)=='boolean' then return v end end
 local m=mem(r);if not m then return false end
 return m.adminAnchor==true or m.garrisonPost~=nil or m.holdPost==true or (m.outpostId~=nil and m.outpostSquadId==nil)
  or (m.stance~=nil and m.stance~='' and m.stance~='route')
end
do local res0=J.Resident;function J.Resident(r) return res0(r) or J.Stationed(r) end end
-- the person this step needs in person: 'giver' / 'target', their uid, the act a radio call may do (or nil)
function J.Step(j)
 if j.st=='invited' or j.st=='offered' or j.st=='ready' then return 'giver',j.giver.uid,RADIO_AT[j.st] end
 if j.st~='active' then return nil end
 local t=j.target
 if j.kind=='supply' then return 'giver',j.giver.uid,'HANDIN' end
 if j.kind=='patrol' then if j.cleared then return nil end;return 'giver',j.giver.uid,nil end
 if j.kind=='courier' and t and t.uid then return 'target',t.uid,'COURIER' end
 if j.kind=='escort' and t and t.uid and not j.follow then return 'target',t.uid,nil end
 if j.kind=='bounty' and t and t.uid then return 'target',t.uid,nil end
 return nil
end
-- where the step's person is and what the survivor should know: changed = true when j.mt changed
function J.Meet(p,j)
 local who,uid,act=J.Step(j);local old=j.mt
 if not uid then j.mt=nil;j.nb=nil;return old~=nil end
 local mt
 if J.Shell(uid) then mt={s='live'};j.nb=nil
 else
  local e=who=='giver' and j.giver or j.target or {}
  local r=J.Record(uid);local px,py=where(p)
  local d=(px and e.x) and math.sqrt(d2(px,py,e.x,e.y)) or math.huge
  local k=J.Stationed(r) and J.KEEP_POST or J.KEEP_ROAD
  if d>J.RADIO_NEAR then mt={s='far'};j.nb=nil
  else
   local t=ms();if not j.nb or t<j.nb then j.nb=t end
   mt={s=(d<k and 'close') or (d<=J.MEET_REACH and 'coming') or 'far',k=k}
   if act and J.Alive(r) and t-j.nb>=J.RADIO_WAIT then mt.r=act end
  end
 end
 j.mt=mt
 return not (old and old.s==mt.s and old.r==mt.r and old.k==mt.k)
end
do local track0=J.Track
 function J.Track()
  track0()
  if not (serverSide() and J.On()) then return end
  for u,b in pairs(J.Data().users) do
   local p,ch=nil,false
   for _,j in ipairs(b.jobs) do if open(j) then p=p or J.Player(u);if p and J.Meet(p,j) then ch=true end elseif j.mt then j.mt=nil end end
   if ch then J.Push(u) end
  end
 end
end
do local view0=J.View
 function J.View(u)
  local a=view0(u);local by={};for _,j in ipairs(J.User(u).jobs) do by[j.id]=j end
  for _,v in ipairs(a.jobs or {}) do local j=by[v.id];if j and j.mt then v.mt={s=j.mt.s,k=j.mt.k,r=j.mt.r} end end
  return a
 end
end
-- the PDA's RADIO key: the same talk, without a body, once the step allows it
function J.Radio(p,args)
 local u=user(p);local b=J.User(u);local j=nil
 for _,x in ipairs(b.jobs) do if x.id==tonumber(args.id) and open(x) then j=x end end
 if not j then return nil end
 J.Meet(p,j)
 local who,uid,act=J.Step(j)
 if not (act and uid and j.mt and j.mt.r==act and tostring(args.act)==act) then return nil end
 local r=J.Record(uid);if not J.Alive(r) or J.Shell(uid) then return nil end
 local fn=J.H[act];if not fn then return nil end
 local ok,text=pcall(fn,r,nil,p);if not ok then print('[Survivor PDA][A-Life contracts] radio: '..tostring(text));return nil end
 J.Log(j,'radio')
 local e=who=='giver' and j.giver or j.target or {}
 return {id=j.id,text=type(text)=='string' and text or '',name=tostring(e.name or '')}
end
do local handle0=J.Handle
 function J.Handle(p,command,args)
  if command=='Radio' then
   if not (p and serverSide() and type(args)=='table') then return end
   local a=J.Radio(p,args)
   if a then if single() then if triggerEvent then triggerEvent('OnServerCommand',J.MODULE,'Radio',a) end elseif sendServerCommand then sendServerCommand(p,J.MODULE,'Radio',a) end end
   J.Push(user(p));return
  end
  return handle0(p,command,args)
 end
end
----------------------------------------------------------------------------
-- (1.0.12, user) the A-Life contracts are the missions on real places: SCOUT a building, DEFEND it against one
-- wave, RECOVER the giver's lost item there; all contracts pay x 2.5 ($500 - $2500), XP x 2.5, Mystery Box x 1.5,
-- and ask 40 % less
----------------------------------------------------------------------------
J.NEWK={scout=true,defend=true,recover=true}
J.DUE.scout=72;J.DUE.defend=72;J.DUE.recover=96
J.PAY.scout=200;J.PAY.defend=400;J.PAY.recover=260
J.XP.scout=120;J.XP.defend=300;J.XP.recover=180
J.BOX.scout=.12;J.BOX.defend=.35;J.BOX.recover=.25
J.WEIGHT.scout=3;J.WEIGHT.recover=3;J.WEIGHT.patrol=(J.WEIGHT.patrol or 0)+3   -- 1.10.16: no defend (its wave did not come), its share to the kill job
J.PAY_MUL=2.5;J.PAY_MIN=300;J.PAY_MAX=1000
-- (user: easy and normal contracts $300 - $500, hard ones $500 - $1000) each kind's pay from its smallest to its
-- biggest ask (j.size 0 - 1; a kind without a size pays the middle)
J.PAYR={supply={300,420},courier={300,440},scout={300,420},recover={320,460},resupply={340,480},patrol={360,500},
 defend={500,800},escort={550,850},bounty={600,900},clear={700,1000}}
function J.PayFor(kind,size)
 local r=J.PAYR[kind] or {300,500};local s=math.max(0,math.min(1,tonumber(size) or .5))
 return math.max(J.PAY_MIN,math.min(J.PAY_MAX,r[1]+(r[2]-r[1])*s))
end
-- (1.0.12 second balance, user) XP 400 - 600 for an easy / normal contract, 600 - 1000 for a hard one, by the size of the ask
J.XPR={supply={400,520},courier={400,540},scout={400,520},recover={420,560},resupply={440,580},patrol={460,600},
 defend={600,850},escort={650,900},bounty={700,950},clear={750,1000}}
J.XP_MAX=1000
function J.XPFor(kind,size)
 local r=J.XPR[kind] or {400,600};local s=math.max(0,math.min(1,tonumber(size) or .5))
 return math.max(400,math.min(J.XP_MAX,r[1]+(r[2]-r[1])*s))
end
-- contracts offered before keep no bigger XP
do local pay0=J.Pay
 function J.Pay(p,j)
  if type(j)=='table' and tonumber(j.xp) then local sc=tonumber(J.Setting('ALifeJobsReward',100)) or 100;j.xp=math.min(j.xp,math.floor(J.XP_MAX*sc/100+.5)) end
  return pay0(p,j)
 end
end
for k,v in pairs(J.BOX) do J.BOX[k]=math.min(.9,v*1.5) end
J.PATROL.n={5,12}
J.AWAY_OK.scout=true;J.AWAY_OK.defend=true
for _,k in ipairs({'scout','defend','recover'}) do J.KINDS[#J.KINDS+1]=k end
J.LOST={'Base.Briefcase','Base.Wallet','Base.Journal','Base.WalkieTalkie1','Base.Locket','Base.Necklace_DogTag'}
J.SCOUT_NEAR=10;J.DEFEND_NEAR=45;J.WAVE_MAX=240000;J.WAVE_STEP=4000;J.WAVE_CALL=10000
do local g0=J.Grow;function J.Grow(p,f) return (tonumber(g0(p,f)) or 0)*.6 end end
do local tg0=J.Targets;function J.Targets(p,giver,kind) if J.NEWK[kind] then return {{x=0}} end;return tg0(p,giver,kind) end end
do local make0=J.Make
 function J.Make(p,giver,kind)
  local j
  if J.NEWK[kind] then
   j=make0(p,giver,'supply');if not j then return nil end
   if not (j.poi and j.poi.x) then   -- no building of the goods' kind near: any other kind of building
    for _,c in ipairs({'meds','food','tools','ammo'}) do
     local h=J.FindSite(j.giver.x,j.giver.y,c)
     if h then j.poi={x=h.x,y=h.y,z=h.z,r=h.r,site=h.site,town=J.Place(h.x,h.y),cat=c};j.poi.place=J.SitePlace(j.poi);break end
    end
   end
   if not (j.poi and j.poi.x) then return nil end
   j.kind=kind;j.item=nil;j.size=0
   if kind=='recover' then j.item={t=J.LOST[1+math.floor(J.Roll()*#J.LOST)] or J.LOST[1],n=1,k=j.poi.cat};j.size=.5 end
   if kind=='defend' then local g=math.max(0,math.min(1,J.Grow(p,giver.factionId)/.6));j.zn=10+math.floor(g*5+.5);j.size=(j.zn-10)/5 end
  else j=make0(p,giver,kind);if not j then return nil end end
  local scale=tonumber(J.Setting('ALifeJobsReward',100)) or 100;local sz=j.size and (.75+.5*j.size) or 1
  local base=J.PayFor(j.kind,j.size)
  j.pay=math.floor(base*scale/100+.5);j.xp=math.floor(J.XPFor(j.kind,j.size)*scale/100+.5);j.box=J.Roll()<(J.BOX[j.kind] or .2)
  return j
 end
end
-- the lost item goes into the building when the survivor comes near (as the supply stash, always there)
do local acc0=J.H.ACCEPT
 J.H.ACCEPT=function(record,shell,p)
  local a,b=acc0(record,shell,p)
  local j=J.Open(J.User(user(p)),record.uid)
  if j and j.kind=='recover' and j.st=='active' and not j.stash then j.stash={ok=true} end
  return a,b
 end
end
-- 'It is done' for a recover job: the item handed over, then paid; without it on you: not yet
do local done0=J.H.DONE
 J.H.DONE=function(record,shell,p)
  local j=J.Open(J.User(user(p)),record.uid)
  if j and j.kind=='recover' and j.st=='ready' and j.item then
   local okT,TS=pcall(require,'PRPGE_TradersServer')
   local have=okT and TS.Count and TS.Count(p,j.item.t) or 0
   if have<1 or not (TS.Take and TS.Take(p,j.item.t,1)) then j.st='active';J.Push(user(p));return J.Say(shell,p,J.T('ALJS_notyet_recover',vars(j))),'answered' end
   j.got=1
  end
  return done0(record,shell,p)
 end
end
function J.WaveSpawn(p,n)
 local ok,DP=pcall(require,'PRPGE_DangerPopulation');if not (ok and type(DP)=='table' and DP.Spawn) or n<=0 then return 0 end
 local r1,r2,mn=DP.RING_SP,DP.RING_MP,DP.MIN_ANY;DP.RING_SP={30,50};DP.RING_MP={30,50};DP.MIN_ANY=25   -- all around, never in sight
 local okS,k=pcall(DP.Spawn,p,n,DP.Players and DP.Players() or {p})
 DP.RING_SP,DP.RING_MP,DP.MIN_ANY=r1,r2,mn
 return (okS and tonumber(k)) or 0
end
function J.DefendTick(p,u,j,inside)
 local t=ms();local okK,K=pcall(require,'PRPGE_KillGuard');local real=okK and type(K)=='table' and K.RealKills and K.RealKills(p) or nil
 local w=j.wv;local ch=false
 if type(w)~='table' then if not inside then return false end
  w={need=math.max(1,math.floor(tonumber(j.zn) or 10)),got=0,spawned=0,at=t,last=t,kb=real};j.wv=w;ch=true end
 if not inside and w.last and t>=w.last then w.at=w.at+(t-w.last) end   -- away: the wave waits
 w.last=t
 if real then local b=tonumber(w.kb);w.kb=real;if inside and b and real>b and w.got<w.need then w.got=math.min(w.need,w.got+(real-b));ch=true end end
 if inside then
  if w.spawned<w.need and (not w.sp or t<w.sp or t-w.sp>=J.WAVE_STEP) then w.sp=t;w.spawned=w.spawned+J.WaveSpawn(p,math.min(5,w.need-w.spawned)) end
  if addSound and (not w.call or t<w.call or t-w.call>=J.WAVE_CALL) then w.call=t;pcall(addSound,p,math.floor(j.poi.x),math.floor(j.poi.y),math.floor(tonumber(j.poi.z) or 0),80,80) end
 end
 if w.got>=w.need or (inside and t>=w.at and t-w.at>=J.WAVE_MAX) then j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');ch=true end
 return ch
end
-- one pass for a job on a place
function J.OnPlace(p,u,j)
 local px,py=where(p);if not (px and j.poi and j.poi.x) then return false end
 local d=math.sqrt(d2(px,py,j.poi.x,j.poi.y))
 if j.kind=='scout' then
  if d<=J.SCOUT_NEAR then j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');return true end
  return false
 end
 if j.kind=='defend' then return J.DefendTick(p,u,j,d<=J.DEFEND_NEAR) end
 if j.kind=='recover' and j.item then
  local ch=false
  if not j.stash then j.stash={ok=true} end
  if not j.stash.at then local ok,put=pcall(J.Stash,p,j);if ok and put then ch=true end end
  if j.stash.at then
   local okT,TS=pcall(require,'PRPGE_TradersServer');local n=okT and TS.Count and TS.Count(p,j.item.t) or 0
   if n>=1 then j.st='ready';J.Log(j,'ready');J.Mail(u,j,'ready');ch=true end
  end
  return ch
 end
 return false
end
do local track2=J.Track
 function J.Track()
  track2()
  if not (serverSide() and J.On()) then return end
  for u,b in pairs(J.Data().users) do
   local p,ch=nil,false
   for _,j in ipairs(b.jobs) do if j.st=='active' and J.NEWK[j.kind] then p=p or J.Player(u);if p and J.OnPlace(p,u,j) then ch=true end end end
   if ch then J.Push(u) end
  end
 end
end
do local view2=J.View
 function J.View(u)
  local a=view2(u);local by={};for _,j in ipairs(J.User(u).jobs) do by[j.id]=j end
  for _,v in ipairs(a.jobs or {}) do local j=by[v.id];if j and type(j.wv)=='table' then v.wv={got=j.wv.got,need=j.wv.need} end end
  return a
 end
end
PRPGE_ALifeJobsServer=J
PRPGE_SP_Jobs=function(p,command,args) if not single() then return false end;J.Handle(p,command,args);return true end
return J
