-- v0.10.58: random mails from survivors who are not players (server-authoritative).
-- From time to time (sandbox option: off / rare / normal / frequent, in in-game hours)
-- each survivor gets one mail from the pool in PRPGE_SurvivorMailData. A mail reaches a
-- survivor at most once in the whole game; the parts of a story arrive in order, some
-- hours apart, and some mails wait for a later in-game day. When the pool is used up,
-- no more mails arrive. Stored per username in ModData PRPGE_SurvMail.
local D=require 'PRPGE_SurvivorMailData'
local Mail=require 'PRPGE_MailServer'
local S={STORE='PRPGE_SurvMail',CHAIN_GAP=10,CHAIN_FIRST=.6,FIRST={2,6}}
-- Hours between two mails for each option value (1 = off).
S.GAPS={false,{20,40},{10,22},{5,11}}
-- v0.10.103: mails of the current world danger stage (field stage) come first this often while some wait.
S.ZONE_FIRST=.4
function S.Stage()
 local ok,Danger=pcall(require,'RPG_Shared_WorldDanger')
 if not ok or type(Danger)~='table' or not Danger.stage then return 0 end
 local ok2,s=pcall(Danger.stage);return ok2 and tonumber(s) or 0
end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
local function roll() return ZombRandFloat and ZombRandFloat(0,1) or (ZombRand and ZombRand(10000)/10000) or .5 end
function S.Hours()
 local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end)
 return ok and tonumber(h) or 0
end
function S.Option()
 -- v0.10.72: a world setting (PDA settings or sandbox); 1 (off) while mail is switched off.
 local v=tonumber(require('PRPGE_Settings').Get('SurvivorMail'))
 if not v or v<1 or v>4 then return 3 end
 return math.floor(v)
end
function S.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(S.STORE) or S._mem
 if not d then S._mem={};d=S._mem end
 d.users=d.users or {}
 return d
end
function S.User(d,u)
 local b=d.users[u];if not b then b={seen={},n=0};d.users[u]=b end
 b.seen=b.seen or {};b.n=tonumber(b.n) or 0
 return b
end
local function between(r,a) return a[1]+(a[2]-a[1])*r end
-- The mails a survivor can get now: not seen yet, the day reached, a story's previous
-- part read long enough ago. Next parts of stories come first more often than not.
function S.Candidates(b,now,stage)
 local day=math.floor(now/24)+1;local fresh,next,zone={}, {}, {}
 stage=stage or S.Stage()   -- v0.10.103: 0 = world danger off (no stage mail)
 for _,e in ipairs(D.POOL) do
  if not b.seen[e.id] and (not e.day or day>=e.day) and (not e.stage or e.stage==stage) then
   if not e.after then fresh[#fresh+1]=e;if e.stage then zone[#zone+1]=e end
   else local at=b.seen[e.after];if at and now-at>=S.CHAIN_GAP then next[#next+1]=e end end
  end
 end
 return fresh,next,zone
end
function S.Pick(b,now,r1,r2,r3,stage)
 local fresh,next,zone=S.Candidates(b,now,stage)
 local list=(#next>0 and (#fresh==0 or (r1 or roll())<S.CHAIN_FIRST)) and next or fresh
 if list==fresh and #zone>0 and (r3 or roll())<S.ZONE_FIRST then list=zone end
 if #list==0 then return nil end
 return list[1+math.floor((r2 or roll())*#list)%#list]
end
function S.Send(u,b,e,now)
 b.seen[e.id]=now;b.n=b.n+1
 return Mail.SystemMail(u,{sys='Survivor',sv=e.id,fx=e.fx})
end
-- One survivor, once an in-game hour.
function S.Hourly(p,rolls)
 local opt=S.Option();local gaps=S.GAPS[opt];if not gaps then return nil end
 local u=user(p);if u=='' then return nil end
 local d=S.Data();local b=S.User(d,u);local now=S.Hours()
 local function r(k) return rolls and rolls[k] or roll() end
 if not b.due then b.due=now+between(r('first'),S.FIRST);return nil end
 if now<b.due then return nil end
 local e=S.Pick(b,now,r('chain'),r('pick'),r('zone'))
 b.due=now+between(r('gap'),gaps)
 if not e then return nil end
 S.Send(u,b,e,now)
 return e.id
end
if Events and Events.EveryHours then
 Events.EveryHours.Add(function()
  if isClient and isClient() then return end   -- 1.0.9: the server's job (the game loads this file on clients too)
  if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then pcall(S.Hourly,p) end;return end
  if getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do pcall(S.Hourly,l:get(i)) end end end
 end)
end
PRPGE_SurvivorMailServer=S
return S
