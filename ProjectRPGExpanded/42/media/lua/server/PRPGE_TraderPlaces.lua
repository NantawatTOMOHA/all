-- Survivor PDA 1.0.11: trader jobs on real places (user: "Kill X zombies around X location like a store, town ... the
-- mission difficulty will be the amount but also how far is the location from us ... real tracking").
-- On top of PRPGE_TradersServer (its functions wrapped once, nothing else changed):
--  * KILL jobs: the kills count only near a real place picked near you when you accept (a building of the trader's
--    kind when one is close: the medic's clinics and pharmacies, the soldiers' police and army posts...);
--  * SURVIVE jobs become HOLD OUT: the hours count only while you stay near that place (half the hours they asked);
--  * SCOUT, new: reach the place and look around;
--  * RECOVER, new: something of the trader's waits in a container of that place (or on its floor): bring it back;
--  * the farther the place, the more the job pays (up to +60 %); the size still follows her trust (TradersServer).
-- Tracked on the server every 2 real seconds (never on a multiplayer client); the PDA, the HUD tracker and the map
-- marker read m.place. Deliver and craft jobs keep no place.
if isClient and isClient() then return {} end
local S=require 'PRPGE_TradersServer'
local T=require 'PRPGE_TradersData'
local P={KINDS={scout=true,recover=true},   -- (1.0.12, user) only scout / recover offers made before keep a place
 BAND={[2]={120,320},[3]={180,450},[4]={260,650},[5]={360,850},[6]={450,1100}},   -- tiles from the survivor, by her trust
 R={kill=90,survive=45,scout=10,recover=50},   -- how near the place counts
 NEW={scout=0,recover=0},   -- (1.0.12, user) no new scout / recover jobs: places are A-Life contracts'                   -- chance a new job of hers is one of these (instead of her own)
 PAY={scout={money=45,xp=350,rep=1},recover={money=80,xp=520,rep=1}},
 VARIANTS=3,MAX_ROOMS=15000,STASH_NEAR=50,
 STEP=8,GAP=10,TRY=12,NEAREST=5}   -- (review) reach test every 8 tiles, 10 empty samples in a row = water / no map
-- what each trader asks to recover (plain Build 42 types)
P.ITEM={MD='Base.FirstAidKit',TC='Base.WalkieTalkie1',SH='Base.Briefcase',MK='Base.Wallet',VG='Base.Bullets45Box',SV='Base.HuntingKnife',EN='Base.Toolbox',SC='Base.Journal'}
-- the kind of building each trader sends you to first
P.LIKES={MD={'pharmacy','hospital','clinic'},TC={'police','army','gunstore'},SH={'bar','motel','warehouse'},MK={'store','supermarket','grocery'},
 VG={'army','police','gas'},SV={'hardware','gas','outdoors'},EN={'hardware','garage','factory','warehouse'},SC={'store','school','office','house'}}
-- pieces of the game's room names -> the kind of building (the A-Life contract list plus a few more)
P.SITES={{'pharmac','pharmacy'},{'hospital','hospital'},{'medical','clinic'},{'clinic','clinic'},{'dentist','clinic'},
 {'gigamart','supermarket'},{'supermarket','supermarket'},{'grocer','grocery'},{'conveni','store'},{'generalstore','store'},{'deli','store'},{'bakery','store'},
 {'restaurant','restaurant'},{'diner','restaurant'},{'pizza','restaurant'},{'burger','restaurant'},{'cafe','restaurant'},
 {'police','police'},{'gunstore','gunstore'},{'gunsmith','gunstore'},{'armysurplus','army'},{'army','army'},{'hunting','gunstore'},
 {'toolstore','hardware'},{'hardware','hardware'},{'warehouse','warehouse'},{'storageunit','warehouse'},{'mechanic','garage'},{'garage','garage'},{'factory','factory'},
 {'classroom','school'},{'school','school'},{'church','church'},{'office','office'},{'gasstore','gas'},{'gasstation','gas'},{'bar','bar'},{'pub','bar'},{'motel','motel'},{'hotel','motel'},
 {'bedroom','house'},{'livingroom','house'},{'kitchen','house'}}
local function roll() return ZombRandFloat and ZombRandFloat(0,1) or (ZombRand and ZombRand(10000)/10000) or .5 end
P.Roll=roll
local function ms() return getTimestampMs and tonumber(getTimestampMs()) or 0 end
local function where(p) local ok,x,y,z=pcall(function() return p:getX(),p:getY(),p:getZ() end);if ok then return tonumber(x),tonumber(y),tonumber(z) or 0 end end
local function d2(ax,ay,bx,by) return (ax-bx)*(ax-bx)+(ay-by)*(ay-by) end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
function P.Kind(name) name=string.lower(tostring(name or ''));for _,e in ipairs(P.SITES) do if string.find(name,e[1],1,true) then return e[2] end end;return nil end
-- the town of a place: Project A-Life's town list when it runs (read only), else none
function P.Town(x,y)
 local A=type(ProjectALife)=='table' and ProjectALife or nil;local T2=A and A.TownRegions
 if T2 and type(T2.at)=='function' then local ok,d=pcall(T2.at,{x=x,y=y});if ok and type(d)=='table' and type(d.label)=='string' then return d.label end end
 return ''
end
-- a place for a job of trader id, at a distance band from (x, y): a room of her kind, else another building, else a
-- house, else open ground at that distance
function P.Find(id,x,y,band,wide)
 local lo,hi=band[1],band[2];local likes={};for _,k in ipairs(P.LIKES[id] or {}) do likes[k]=true end
 local best={{},{},{}}
 pcall(function()
  local rooms=ArrayList.new();getWorld():getMetaGrid():getRoomsIntersecting(math.floor(x)-hi,math.floor(y)-hi,hi*2,hi*2,rooms)
  local n=math.min(rooms:size(),P.MAX_ROOMS)
  for i=0,n-1 do local def=rooms:get(i)
   if def then
    local k=P.Kind(def:getName())
    if k then
     local w,h=def:getW() or 2,def:getH() or 2;local rx,ry=def:getX()+math.floor(w/2),def:getY()+math.floor(h/2)
     local dd=d2(rx,ry,x,y)
     if dd>=lo*lo and dd<=hi*hi then
      local e={x=rx,y=ry,z=def:getZ() or 0,site=k,r={x=def:getX(),y=def:getY(),w=w,h=h},dd=dd}
      local tier=likes[k] and 1 or (k~='house' and 2 or 3);local l=best[tier];l[#l+1]=e
     end
    end
   end
  end
 end)
 -- (review) only rooms (never open ground: water, the far bank, outside the map), the nearest of a tier first, the first
 -- one with land all the way there (P.Reach); none in the band: the search widens once; at last the nearest room
 local any=nil
 for _,l in ipairs(best) do
  if #l>0 then
   table.sort(l,function(a,b) return a.dd<b.dd end)
   any=any or l[1]
   local n=math.min(#l,P.TRY);local start=math.floor(roll()*math.min(n,P.NEAREST))
   for k=0,n-1 do local i=start+k;i=i-math.floor(i/n)*n;local e=l[i+1];if e and P.Reach(x,y,e.x,e.y) then e.dd=nil;return e end end
  end
 end
 if not wide then local e=P.Find(id,x,y,{0,math.floor(hi*1.5)},true);if e then return e end end
 if any then any.dd=nil end
 return any
end
-- land all the way from (x0, y0) to (x1, y1): every 8 tiles a map zone (road, town, forest, field, farm...) or a room;
-- a long stretch with neither is water or the edge of the map (read from the map data: nothing needs to be loaded)
function P.Reach(x0,y0,x1,y1)
 local okM,mg=pcall(function() return getWorld():getMetaGrid() end);if not (okM and mg and mg.getZonesAt) then return true end
 local steps=math.floor(math.sqrt(d2(x0,y0,x1,y1))/P.STEP);local gap=0
 for i=1,steps do
  local sx,sy=math.floor(x0+(x1-x0)*i/steps),math.floor(y0+(y1-y0)*i/steps)
  local ok,land=pcall(function()
   if mg.getRoomAt and mg:getRoomAt(sx,sy,0) then return true end
   local zs=mg:getZonesAt(sx,sy,0);return zs~=nil and zs:size()>0
  end)
  if not ok or land then gap=0 else gap=gap+1;if gap>=P.GAP then return false end end
 end
 return true
end
-- a kill job at a place the survivor stands in: zombies to kill there (a cleared area could never be finished); at most
-- what the job still asks, never more than its whole count in all, out of sight (PRPGE_DangerPopulation's rules, closer)
function P.TopUp(p,m)
 local t=ms();if m.tuAt and t>=m.tuAt and t-m.tuAt<30000 then return false end;m.tuAt=t
 local left=(tonumber(m.n) or 0)-(tonumber(m.got) or 0);local made=tonumber(m.spawned) or 0;local cap=(tonumber(m.n) or 0)-made
 if left<=0 or cap<=0 then return false end
 local ok,DP=pcall(require,'PRPGE_DangerPopulation');if not (ok and type(DP)=='table' and DP.Count and DP.Spawn) then return false end
 local okC,c=pcall(DP.Count,{p});local live=okC and type(c)=='table' and c[1] and ((c[1].game or 0)+(c[1].extra or 0)) or 99
 local want=math.min(8,left);if live>=want then return false end
 local r1,r2,mn=DP.RING_SP,DP.RING_MP,DP.MIN_ANY;DP.RING_SP={25,45};DP.RING_MP={25,45};DP.MIN_ANY=20
 local okS,n=pcall(DP.Spawn,p,math.min(4,want-live,cap),DP.Players and DP.Players() or {p})
 DP.RING_SP,DP.RING_MP,DP.MIN_ANY=r1,r2,mn
 if okS and tonumber(n) and n>0 then m.spawned=made+n;return true end
 return false
end
-- a new job of hers may be a scout or a recover job (generic texts Mis_gen_<kind>_<1..3>)
local NewJob=S.NewJob
S.NewJob=function(d,b,u,id,rel,salt,...)
 local m=NewJob(d,b,u,id,rel,salt,...)
 if type(m)~='table' then return m end
 local r=roll()
 local kind=(r<P.NEW.scout and 'scout') or (r<P.NEW.scout+P.NEW.recover and P.ITEM[id] and 'recover') or nil
 if kind then
  local pay=P.PAY[kind];local tier=math.max(2,(T.Tier(rel.rep)));local k=1+(tier-2)*.15
  m.kind=kind;m.tid='gen_'..kind..'_'..tostring(1+math.floor(roll()*P.VARIANTS));m.n=1
  m.item=kind=='recover' and P.ITEM[id] or nil
  m.money=math.floor(pay.money*k+.5);m.xp=math.floor(pay.xp*k+.5);m.rep=pay.rep;m.sp=nil
 end
 return m
end
-- accepting one of these: the place, near where you stand now; the farther it is, the more it pays
local Accept=S.Accept
S.Accept=function(p,a,...)
 local e,x=Accept(p,a,...)
 if e~=nil then return e,x end
 pcall(function()
  local d=S.Data();local b=S.User(d,user(p));local m=nil
  for _,j in ipairs(b.active) do if j.mid==tonumber(a.mid) then m=j end end
  if not (m and P.KINDS[m.kind]) then return end
  local px,py=where(p);if not px then return end
  local rel=S.Rel(b,m.tr);local tier=math.max(2,math.min(6,(T.Tier(rel.rep))))
  local pl=P.Find(m.tr,px,py,P.BAND[tier] or P.BAND[3]);if not pl then return end   -- (no room anywhere: the job as before)
  pl.town=P.Town(pl.x,pl.y);pl.dist=math.floor(math.sqrt(d2(pl.x,pl.y,px,py)));pl.rad=P.R[m.kind]
  m.place=pl
  if m.kind=='survive' then P.Defend(m,tier) end   -- (1.0.12) a defence: waves, not hours of waiting
  if m.kind=='kill' then m.got=0;m.kb=nil;m.spawned=0;m.n=math.max(5,math.floor((tonumber(m.n) or 10)*.6+.5)) end   -- (review) at one place: fewer
  local k=1+math.min(.6,pl.dist/1500*.6);m.bonus=k
  m.money=math.floor((m.money or 0)*k+.5);m.xp=math.floor((m.xp or 0)*k+.5)
 end)
 return e,x
end
-- the count of a placed job (what the tracker counted there); the others as before
local Progress=S.Progress
S.Progress=function(p,m,...)
 if type(m)=='table' and type(m.place)=='table' then
  if m.kind=='kill' then return math.min(m.n,math.floor(tonumber(m.got) or 0)) end
  if m.kind=='survive' then return math.min(m.n,math.floor(tonumber(m.held) or 0)) end
  if m.kind=='scout' then return m.seen and 1 or 0 end
 end
 if type(m)=='table' and m.kind=='scout' then return m.seen and 1 or 0 end   -- (1.0.12) no place found: P.Replace may count it done
 return Progress(p,m,...)
end
-- the goods of a recover job, put into one container of the place's room once you come near (or on its floor)
function P.Stash(p,m)
 local pl=m.place;local px,py=where(p);if not (pl and px) or d2(px,py,pl.x,pl.y)>P.STASH_NEAR*P.STASH_NEAR then return false end
 local now=ms();if m.stTry and now>=m.stTry and now-m.stTry<15000 then return false end;m.stTry=now
 local cell=getCell and getCell();if not cell then return false end
 local r=type(pl.r)=='table' and pl.r or {x=pl.x-3,y=pl.y-3,w=7,h=7};local z=tonumber(pl.z) or 0
 local w,h=math.min(40,math.max(1,math.floor(r.w or 1))),math.min(40,math.max(1,math.floor(r.h or 1)))
 local boxes,floor,missing={},{},0
 for x=r.x,r.x+w-1 do for y=r.y,r.y+h-1 do
  local sq=cell:getGridSquare(x,y,z)
  if not sq then missing=missing+1 else
   floor[#floor+1]=sq;local objs=sq:getObjects()
   for i=0,objs:size()-1 do local o=objs:get(i)
    if o and not (instanceof and (instanceof(o,'IsoWorldInventoryObject') or instanceof(o,'IsoDeadBody') or instanceof(o,'IsoPlayer'))) then
     for k=0,(o:getContainerCount() or 0)-1 do local c=o:getContainerByIndex(k);if c then boxes[#boxes+1]=c end end
    end
   end
  end
 end end
 if #boxes>0 then
  local c=boxes[1+math.floor(roll()*#boxes)] or boxes[1];local it=c:AddItem(m.item)
  if it and isServer and isServer() and c:isExplored() and sendAddItemToContainer then sendAddItemToContainer(c,it) end
 elseif missing==0 and #floor>0 then
  local sq=floor[1+math.floor(roll()*#floor)] or floor[1];sq:AddWorldInventoryItem(m.item,.5,.5,0)
 else return false end
 m.stashed=true;return true
end
-- (1.0.12 report: scout jobs with no place on the map) a scout job accepted while no place was found looks for one
-- again (every 30 s, near the survivor); after 3 tries without one it counts as done: report to the trader
P.RETRY_MS=30000;P.RETRY_TRIES=3
function P.Replace(p,b,m,px,py)
 local t=ms();if m.rpt and t>=m.rpt and t-m.rpt<P.RETRY_MS then return false end;m.rpt=t
 local rel=S.Rel(b,m.tr);local tier=math.max(2,math.min(6,(T.Tier(rel.rep))))
 local ok,pl=pcall(P.Find,m.tr,px,py,P.BAND[tier] or P.BAND[3])
 if ok and type(pl)=='table' then
  pl.town=P.Town(pl.x,pl.y);pl.dist=math.floor(math.sqrt(d2(pl.x,pl.y,px,py)));pl.rad=P.R[m.kind];m.place=pl;m.rpn=nil;return true
 end
 m.rpn=(tonumber(m.rpn) or 0)+1
 if m.rpn>=P.RETRY_TRIES then m.seen=true;return true end
 return false
end
-- the tracker: kills and hours near the place, the place reached, the goods placed
function P.Track(p)
 if not S.Enabled() then return false end
 local d=S.Data();local b=d.users[user(p)];if not b then return false end
 local px,py=where(p);if not px then return false end
 local changed=false;local real=nil;local h=S.Hours()
 for _,m in ipairs(b.active or {}) do
  if type(m.place)=='table' and (m.kind=='kill' or m.kind=='survive') then P.Unplace(m);changed=true end   -- (1.0.12) back to its plain form
  if m.kind=='scout' and type(m.place)~='table' and not m.seen and P.Replace(p,b,m,px,py) then changed=true end   -- (1.0.12 report) a scout job without a place
  local pl=m.place
  if type(pl)=='table' then
   local inside=d2(px,py,pl.x,pl.y)<=(pl.rad or 50)*(pl.rad or 50)
   if m.kind=='kill' then
    if real==nil then local ok,K=pcall(require,'PRPGE_KillGuard');real=ok and type(K)=='table' and K.RealKills and K.RealKills(p) or false end
    if real then
     local before=tonumber(m.kb);m.kb=real
     if inside and before and real>before and (tonumber(m.got) or 0)<m.n then m.got=math.min(m.n,(tonumber(m.got) or 0)+(real-before));changed=true end
    end
    if inside and (tonumber(m.got) or 0)<m.n then pcall(P.TopUp,p,m) end
   elseif m.kind=='survive' then
    if m.dv~=1 then P.Defend(m,3,true);changed=true end   -- (1.0.12) a hold-out accepted before: waves from now on
    if real==nil then local ok,K=pcall(require,'PRPGE_KillGuard');real=ok and type(K)=='table' and K.RealKills and K.RealKills(p) or false end
    if P.DefendTick(p,m,inside,real) then changed=true end
   elseif m.kind=='scout' then
    if inside and not m.seen then m.seen=true;changed=true end
   elseif m.kind=='recover' then
    if not m.stashed then local ok,put=pcall(P.Stash,p,m);if ok and put then changed=true end end
   end
  end
 end
 if changed then P.dirty[user(p)]=true end
 local u=user(p);local t=ms();local ls=P.synced[u]
 if P.dirty[u] and (not ls or t<ls or t-ls>=4000) then P.dirty[u]=nil;P.synced[u]=t;pcall(S.Sync,p) end   -- the PDA hears it, at most every 4 s
 return changed
end
----------------------------------------------------------------------------
-- (1.0.12, Workshop comment: waiting in one spot for days is torture) a hold-out on a place is a DEFENCE: waves of
-- zombies come to the place; each is held when its count is put down there (or after 4 minutes held), 45 s apart
----------------------------------------------------------------------------
P.WAVE_GAP=45000;P.WAVE_MAX=240000;P.WAVE_CALL=10000;P.WAVE_STEP=4000
function P.Defend(m,tier,old)
 -- (user) ONE wave of 10 - 15 zombies (more with more trust); they come from all around, out of sight
 local was=old and (tonumber(m.held) or 0)>=(tonumber(m.n) or 1)   -- an old hold-out already held: stays done
 if not old then m.hours=tonumber(m.hours) or tonumber(m.n) or 8 end
 tier=math.max(2,math.min(6,math.floor(tonumber(tier) or 3)))
 m.n=1;m.ws=math.min(15,10+math.floor((tier-2)*1.25+.5))
 m.held=was and 1 or 0;m.wv=nil;m.wnext=nil;m.lh=nil;m.dv=1
end
function P.WaveSpawn(p,n)
 local ok,DP=pcall(require,'PRPGE_DangerPopulation');if not (ok and type(DP)=='table' and DP.Spawn) or n<=0 then return 0 end
 local r1,r2,mn=DP.RING_SP,DP.RING_MP,DP.MIN_ANY;DP.RING_SP={30,50};DP.RING_MP={30,50};DP.MIN_ANY=25   -- all around, never in sight
 local okS,k=pcall(DP.Spawn,p,n,DP.Players and DP.Players() or {p})
 DP.RING_SP,DP.RING_MP,DP.MIN_ANY=r1,r2,mn
 return (okS and tonumber(k)) or 0
end
-- a noise at the place: the wave comes to it
function P.Call(p,m)
 local pl=m.place;if not (pl and addSound) then return end
 pcall(addSound,p,math.floor(pl.x),math.floor(pl.y),math.floor(tonumber(pl.z) or 0),80,80)
end
function P.DefendTick(p,m,inside,real)
 if (tonumber(m.held) or 0)>=(tonumber(m.n) or 0) then return false end
 local t=ms();local ch=false;local w=m.wv
 if type(w)=='table' then
  if not inside and w.last and t>=w.last then w.at=w.at+(t-w.last) end   -- away: the wave waits
  w.last=t
  if real then local b=tonumber(w.kb);w.kb=real;if inside and b and real>b and w.got<w.need then w.got=math.min(w.need,w.got+(real-b));ch=true end end
  if inside then
   if w.spawned<w.need and (not w.sp or t<w.sp or t-w.sp>=P.WAVE_STEP) then w.sp=t;w.spawned=w.spawned+P.WaveSpawn(p,math.min(5,w.need-w.spawned)) end
   if not w.call or t<w.call or t-w.call>=P.WAVE_CALL then w.call=t;P.Call(p,m) end
  end
  if w.got>=w.need or (inside and t>=w.at and t-w.at>=P.WAVE_MAX) then m.held=(tonumber(m.held) or 0)+1;m.wv=nil;m.wnext=t+P.WAVE_GAP;ch=true end
 elseif inside and (not m.wnext or t>=m.wnext or m.wnext-t>P.WAVE_GAP) then
  m.wv={need=math.max(1,math.floor(tonumber(m.ws) or 4)),got=0,spawned=0,at=t,last=t,kb=real or nil};m.wnext=nil;P.Call(p,m);ch=true
 end
 return ch
end
-- (1.0.12, user: trader jobs are not on places) a kill / survive job accepted on a place goes back to its plain form
function P.Unplace(m)
 m.place=nil;m.bonus=nil;m.got=nil;m.kb=nil;m.spawned=nil;m.tuAt=nil;m.wv=nil;m.wnext=nil;m.lh=nil
 if m.kind=='survive' then m.n=math.max(4,math.floor(tonumber(m.hours) or (m.dv==1 and 24) or (tonumber(m.n) or 4)*2));m.held=nil;m.dv=nil;m.ws=nil end
end
P.dirty={};P.synced={}
function P.Run()
 if isClient and isClient() then return end
 if not (isServer and isServer()) then local p=getSpecificPlayer and getSpecificPlayer(0);if p then pcall(P.Track,p) end;return end
 if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do local q=l:get(i);if q then pcall(P.Track,q) end end end end
end
local last=0
require('PRPGE_Tick').Add(function() local t=ms();if t>=last and t-last<2000 then return end;last=t;P.Run() end,30,'TraderPlaces')
PRPGE_TraderPlaces=P
return P
