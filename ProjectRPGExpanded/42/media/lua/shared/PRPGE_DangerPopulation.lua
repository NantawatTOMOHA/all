-- v0.10.95 (Survivor PDA): the zombie amount of a new danger stage while you play.
-- The game's population manager keeps the amount it was started with until the world loads again
-- (PRPGE_DangerRules puts the danger amount in place before that, at every load). When a stage raises the amount
-- during a session, this brings the loaded world up to it: every in-game minute, around each player, the zombies the
-- game spawned are counted (90 tiles) and the missing share comes in out of sight (1.0.9: 55-80 tiles away, 42-58 on a
-- server; outdoors, never in a room, a safehouse or a walled yard, never near any player). Runs in single player and on the server, never on an MP
-- client. A lower amount is not taken away mid-session (the game would refill it): it applies from the next load.
local Rules=require 'PRPGE_DangerRules'
local Danger=require 'PRPGE_DangerForce'   -- the stage an admin fixed counts too
-- 1.0.9 (player report: 'they spawn right in front of your eyes, even in our closed base'): 55-80 tiles away (42-58
-- on a server), 40 from every player, out of sight, outside safehouses and walls; counted up to 90 tiles
local P={RADIUS=90,PER_MINUTE=4,MAX_EXTRA=120,TAG='PRPGE_DangerExtra',spawned=0,broken=false,
 RING_SP={55,80},RING_MP={42,58},MIN_ANY=40,ENCLOSE=30,BASE=90,TRIES=16}
local OUTFITS={'Generic01','Generic02','Generic03','Young','Biker','Farmer','Tourist'}
local TWO_PI=math.pi*2
local function authority() return not (type(isClient)=='function' and isClient()) end
local function mp() return type(isServer)=='function' and isServer() end
function P.Players()
 local t={}
 if mp() and getOnlinePlayers then
  local list=getOnlinePlayers();if list then for i=0,list:size()-1 do t[#t+1]=list:get(i) end end
 else
  local n=getNumActivePlayers and getNumActivePlayers() or 1
  for i=0,math.max(0,n-1) do local p=getSpecificPlayer(i);if p then t[#t+1]=p end end
 end
 local alive={};for _,p in ipairs(t) do if not p:isDead() then alive[#alive+1]=p end end
 return alive
end
local function safeSquare(x,y,z)
 local cell=getCell();local sq=cell and cell:getGridSquare(x,y,z)
 if not sq then return false end
 if not sq:isOutside() or sq:getBuilding() or sq:getRoom() or not sq:isSolidFloor() or sq:haveFire() then return false end
 return true
end
-- 1.0.9: a local player sees the square (single player / split screen; a server has no sight)
local sightOk=true
function P.Seen(sq)
 if mp() or not sightOk then return false end
 local ok,v=pcall(function()
  local n=getNumActivePlayers and getNumActivePlayers() or 1
  for i=0,math.max(0,n-1) do if sq:isCanSee(i) or sq:isCouldSee(i) then return true end end
  return false
 end)
 if not ok then sightOk=false;return false end
 return v
end
local shOk=true
function P.Safehouse(sq)
 if not shOk or not SafeHouse or not SafeHouse.getSafeHouse then return false end
 local ok,v=pcall(SafeHouse.getSafeHouse,sq);if not ok then shOk=false;return false end
 return v~=nil
end
-- closed in: a wall, fence or closed door on all four sides within ENCLOSE tiles (a base's yard)
local DIRS={{1,0},{-1,0},{0,1},{0,-1}}
function P.Enclosed(x,y,z,len)
 local cell=getCell();if not cell:getGridSquare(x,y,z) then return false end
 for _,d in ipairs(DIRS) do
  local cur=cell:getGridSquare(x,y,z);local open=true
  for s=1,len or P.ENCLOSE do
   local nx=cell:getGridSquare(x+d[1]*s,y+d[2]*s,z)
   if not nx then break end   -- not loaded: open that way
   if cur:isBlockedTo(nx) then open=false;break end
   cur=nx
  end
  if open then return false end
 end
 return true
end
-- a wall, fence or closed door on the straight way between two squares (walked one side step at a time)
function P.WallBetween(x0,y0,x1,y1)
 local cell=getCell();local dx,dy=x1-x0,y1-y0;local sx=dx>0 and 1 or -1;local sy=dy>0 and 1 or -1
 local ax,ay=math.abs(dx),math.abs(dy);local x,y=x0,y0;local ix,iy=0,0
 local cur=cell:getGridSquare(x,y,0);if not cur then return false end
 while ix<ax or iy<ay do
  if iy>=ay or (ix<ax and (.5+ix)/ax<(.5+iy)/ay) then x=x+sx;ix=ix+1 else y=y+sy;iy=iy+1 end
  local nx=cell:getGridSquare(x,y,0);if not nx then return false end
  if cur:isBlockedTo(nx) then return true end
  cur=nx
 end
 return false
end
-- a survivor inside walls (all four ways closed within BASE tiles: a base, however big): a spot needs a wall between
-- it and the survivor, so it is never inside the same base
function P.FindSpot(player,players)
 local px,py=player:getX(),player:getY();local ring=mp() and P.RING_MP or P.RING_SP
 local fx,fy=math.floor(px),math.floor(py);local inBase=P.Enclosed(fx,fy,0,P.BASE)
 local others={};for _,q in ipairs(players or {player}) do others[#others+1]={q:getX(),q:getY()} end
 local min2=P.MIN_ANY*P.MIN_ANY
 for attempt=1,P.TRIES do
  local a=(ZombRand(1000000)/1000000)*TWO_PI
  local r=ring[1]+ZombRand(ring[2]-ring[1]+1)
  local x,y=math.floor(px+math.cos(a)*r),math.floor(py+math.sin(a)*r)
  local far=true
  for _,o in ipairs(others) do local dx,dy=x-o[1],y-o[2];if dx*dx+dy*dy<min2 then far=false;break end end
  if far and safeSquare(x,y,0) then
   local sq=getCell():getGridSquare(x,y,0)
   if not P.Seen(sq) and not P.Safehouse(sq) and not P.Enclosed(x,y,0) and (not inBase or P.WallBetween(fx,fy,x,y)) then return x,y,0 end
  end
 end
end
-- Zombies near each player: the game's and ours (tagged).
function P.Count(players)
 local res={};for i,p in ipairs(players) do res[i]={game=0,extra=0} end
 local list=getCell():getZombieList();local r2=P.RADIUS*P.RADIUS
 -- 1.0.4: the players' places read once; for each zombie the distance first, the rest only when it is near one
 local pos={};for k,p in ipairs(players) do pos[k]={p:getX(),p:getY()} end
 local isNPC=require('PRPGE_NPCs').IsNPC
 for i=0,list:size()-1 do
  local z=list:get(i)
  local zx,zy=z:getX(),z:getY();local kind=nil
  for k=1,#pos do
   local dx,dy=zx-pos[k][1],zy-pos[k][2]
   if dx*dx+dy*dy<=r2 then
    if kind==nil then kind=(z:isDead() or isNPC(z)) and 'skip' or (z:getModData()[P.TAG]==true and 'extra' or 'game') end   -- 1.0.3: NPCs are not zombies
    if kind=='skip' then break end
    if kind=='extra' then res[k].extra=res[k].extra+1 else res[k].game=res[k].game+1 end
   end
  end
 end
 return res
end
function P.Spawn(player,n,players)
 local made=0
 for i=1,n do
  local x,y,z=P.FindSpot(player,players);if not x then break end
  local list=addZombiesInOutfit(x,y,z,1,OUTFITS[1+ZombRand(#OUTFITS)],50)
  local count=list and list:size() or 0
  for j=0,count-1 do
   local zed=list:get(j);zed:getModData()[P.TAG]=true
   -- speed and health of the stage (in MP the server's World Danger pass does it once the zombie has its ID)
   if not mp() then Danger.applyZombie(zed,true) end
   made=made+1
  end
 end
 P.spawned=P.spawned+made
 return made
end
-- One minute: how many extra zombies each player's area still needs.
function P.Tick()
 if P.broken or not authority() then return end
 local ok,err=pcall(function()
  local f=Rules.Factor();P.factor=f
  if f<=1.02 then return end
  local players=P.Players();if #players==0 then return end
  local counts=P.Count(players)
  -- (1.0.12 report: 'zombies spawned endlessly') a budget per survivor and stage: killed extras are not replaced
  local fk=math.floor(f*100+.5);if P.fk~=fk then P.fk=fk;P.made={} end
  for k,p in ipairs(players) do
   local c=counts[k];local want=math.min(P.MAX_EXTRA,math.floor(c.game*(f-1)+.5))
   local id=tostring(p.getUsername and p:getUsername() or k);local done=P.made[id] or 0
   local missing=math.min(want-c.extra,want-done)
   if missing>0 then P.made[id]=done+(tonumber(P.Spawn(p,math.min(P.PER_MINUTE,missing),players)) or 0) end
  end
 end)
 if not ok then P.broken=true;print('[Survivor PDA] danger population off: '..tostring(err)) end
end
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(P.Tick) end
return P
