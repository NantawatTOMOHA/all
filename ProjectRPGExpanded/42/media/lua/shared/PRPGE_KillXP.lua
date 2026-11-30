-- Survivor PDA 1.0.12 (user): kill XP by the kind of zombie and the world danger stage. Before, every kill paid KillXP
-- (16) whatever the zombie and the stage. Now a kill pays the XP of its kind
--   walker (shambler) KillXP 16 / fast shambler KillXPFastShambler 22 / sprinter KillXPSprinter 32 / crawler KillXPCrawler 12
-- times the share of the danger stage the world is in (DangerKillXP1..5: 100 / 125 / 150 / 200 / 300 %; danger off = stage 1)
-- before the rest of the kill XP rules (lucky XP, equipment, bandits double, companions' share, XP events).
-- The kind is read from the zombie when the kill is paid with it (getSpeedType 1 sprinter / 2 fast / 3 shambler,
-- isCrawling); a kill paid without it (the single-player kill counter, a multiplayer kill the server reconciles) takes
-- the kind of that survivor's oldest unpaid death of the last K.TTL ms (server/PRPGE_KillXPServer.lua notes them).
local K={KINDS={'walker','fast','sprinter','crawler'},
 KEYS={walker='KillXP',fast='KillXPFastShambler',sprinter='KillXPSprinter',crawler='KillXPCrawler'},
 DEFAULT={walker=16,fast=22,sprinter=32,crawler=12},STAGE={100,125,150,200,300},queue={},TTL=30000,MAX=80,stats={}}
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);v=ok and tonumber(v) or nil;if not v or v~=v then return default end;return v end
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function zCrawl(z) return z:isCrawling() end
local function zSpeed(z) return z:getSpeedType() end
local function zWalk(z) return z:getWalkType() end
local function zMD(z) return z:getModData() end
K.NEAR=25
local function players()
 local out={}
 if getOnlinePlayers and isServer and isServer() then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do out[#out+1]=l:get(i) end end
 elseif getSpecificPlayer then for i=0,3 do local p=getSpecificPlayer(i);if p then out[#out+1]=p end end end
 return out
end
function K.Killer(z)
 if not z then return nil end
 local a=nil;pcall(function() a=z:getAttackedBy() end)
 if a then if instanceof and instanceof(a,'IsoPlayer') then return a end;return nil end
 local okX,zx=pcall(function() return z:getX() end);local okY,zy=pcall(function() return z:getY() end)
 if not (okX and okY and zx and zy) then return nil end
 local best,bd=nil,K.NEAR*K.NEAR
 for _,p in ipairs(players()) do
  local ok,dx,dy=pcall(function() return p:getX()-zx,p:getY()-zy end)
  if ok and dx and dy then local d=dx*dx+dy*dy;if d<=bd then local okD,dead=pcall(function() return p:isDead() end);if not (okD and dead) then best,bd=p,d end end end
 end
 return best
end
function K.TypeOf(z)
 if not z then return nil end
 local ok,c=pcall(zCrawl,z);if ok and c then return 'crawler' end
 local ok2,s=pcall(zSpeed,z);s=ok2 and tonumber(s) or nil
 if s==1 then return 'sprinter' elseif s==2 then return 'fast' elseif s==3 then return 'walker' end
 local ok3,w=pcall(zWalk,z)
 if ok3 and type(w)=='string' then w=w:lower();if w:find('^sprint') then return 'sprinter' elseif w:find('^slow') then return 'walker' end;return 'fast' end
 return 'walker'
end
function K.Base(kind) return math.max(0,math.floor(cfg(K.KEYS[kind] or 'KillXP',K.DEFAULT[kind] or 16))) end
-- the danger stage the world is in (1..5; danger off counts as stage 1), read at most once a second
local stageAt,stageV=-1e9,1
function K.Stage()
 local t=ms();if t-stageAt<1000 and t>=stageAt then return stageV end
 stageAt=t;local s=0
 local ok,D=pcall(require,'PRPGE_DangerForce');if ok and type(D)=='table' and D.stage then local ok2,v=pcall(D.stage);s=ok2 and tonumber(v) or 0 end
 stageV=math.max(1,math.min(5,math.floor(s)));return stageV
end
function K.Share(stage) stage=math.max(1,math.min(5,math.floor(tonumber(stage) or 1)));return math.max(0,cfg('DangerKillXP'..stage,K.STAGE[stage]))/100 end
function K.XP(kind,stage) return math.floor(K.Base(kind or 'walker')*K.Share(stage or K.Stage())+.5) end
-- a death of a zombie a survivor killed (its kind kept until the kill is paid)
function K.Note(p,z)
 if not p or not z then return end
 local okM,md=pcall(zMD,z);if okM and md and md.PRPGE_KXPpaid then return end   -- already paid with the zombie
 local kind=K.TypeOf(z) or 'walker'
 if okM and md then md.PRPGE_KXPkind=kind end
 local u=user(p);local q=K.queue[u];if not q then q={};K.queue[u]=q end
 q[#q+1]={at=ms(),kind=kind,z=z}
 while #q>K.MAX do table.remove(q,1) end
end
-- the kind of the kill being paid: the zombie's own, else the oldest unpaid death noted for this survivor
function K.Take(p,z)
 local u=p and user(p) or '';local q=K.queue[u];local t=ms()
 if z then
  local kind=nil
  local okM,md=pcall(zMD,z);if okM and md then kind=md.PRPGE_KXPkind;md.PRPGE_KXPpaid=true end
  if q then for i,e in ipairs(q) do if e.z==z then table.remove(q,i);kind=kind or e.kind;break end end end
  return kind or K.TypeOf(z) or 'walker'
 end
 if q then
  while #q>0 do local e=table.remove(q,1);if t-e.at<=K.TTL and t>=e.at then return e.kind end end
 end
 return 'walker'
end
-- the base XP of one zombie kill (CalculateXP's context.zombie may be nil)
function K.ForKill(p,z)
 local kind=K.Take(p,z);local xp=K.XP(kind,K.Stage())
 K.stats[kind]=(K.stats[kind] or 0)+1
 return xp,kind
end
PRPGE_KillXP=K
return K
