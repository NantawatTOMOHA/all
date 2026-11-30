-- Survivor PDA: your A-LIFE CONTRACTS as the server sent them (PRPGE_ALifeJobsServer); asked when the PDA page opens
-- and kept current by the server's pushes. Nothing is decided here.
local C={MODULE='PRPGEJobs',state={jobs={}}}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local asked=-100
function C.Ask(command,args)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return false end
 if single() then return PRPGE_SP_Jobs and PRPGE_SP_Jobs(p,command,args or {}) or false end
 if sendClientCommand then sendClientCommand(p,C.MODULE,command,args or {});return true end
 return false
end
function C.Sync(force) local t=now();if not force and t-asked<10 then return false end;asked=t;return C.Ask('Sync',{}) end
-- the place of a job in the reader's own language: the building (pharmacy, police station...) and its town
function C.Place(j,what)
 local T=PRPGE_TradersClient and PRPGE_TradersClient.T or function(k,fb) return fb end
 if what=='poi' or what=='scout' or what=='defend' or (what==nil and (j.kind=='supply' or j.kind=='recover' or j.kind=='scout' or j.kind=='defend')) then local q=j.poi or {}
  if q.site then return T('ALJ_site_'..q.site,q.site)..', '..tostring(q.town or '') end
  if q.town then return T('ALJ_site_none','Houses and shops')..', '..tostring(q.town) end
 end
 if what=='target' or what=='home' then if what=='target' and j.target and j.target.place then return j.target.place end end
 if what==nil and j.target and j.target.place then return j.target.place end
 return (j.giver and j.giver.place) or ''
end
function C.Open() local n=0;for _,j in ipairs(C.state.jobs or {}) do if j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready' then n=n+1 end end;return n end
-- a supply job: do you carry what is still needed (counted every 2 real seconds, not every frame)
C.carry={}
function C.Carrying(j)
 local it=j.item;if not it then return true end
 local need=(tonumber(it.n) or 1)-(tonumber(j.got) or 0);if need<=0 then return true end
 local t=getTimestampMs and getTimestampMs() or 0;local e=C.carry[j.id]
 if not e or t<e.at or t-e.at>2000 then local M=PRPGE_Mail;local n=M and M.ItemCount and M.ItemCount(it.t) or 0;e={at=t,n=tonumber(n) or 0};C.carry[j.id]=e end
 return e.n>=need
end
-- where to go now for a job (the giver, the place to look, the target, home...): x, y and what it is
function C.Goal(j)
 local g=j.giver or {};local t=j.target or {}
 if j.st=='invited' or j.st=='offered' or j.st=='ready' then return g.x,g.y,'giver' end
 if j.kind=='scout' or j.kind=='defend' then if j.poi and j.poi.x then return j.poi.x,j.poi.y,j.kind end;return g.x,g.y,'giver' end   -- (1.0.12) on a place
 if j.kind=='supply' or j.kind=='recover' then if j.poi and j.poi.x and not C.Carrying(j) then return j.poi.x,j.poi.y,'poi' end;return g.x,g.y,'giver' end
 if j.kind=='escort' then if j.follow then return j.hx or g.x,j.hy or g.y,'home' end;return t.x,t.y,'target' end   -- (review) where it ends
 if j.kind=='patrol' then if j.cleared then return j.hx or g.x,j.hy or g.y,'phome' end;return g.x,g.y,'patrol' end   -- 1.0.11
 return t.x,t.y,'target'
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(m,c,a)
 if m~=C.MODULE or type(a)~='table' then return end
 if c=='State' then a.jobs=type(a.jobs)=='table' and a.jobs or {};a.at=now();C.state=a end
end) end
-- a game started or a new survivor: nothing of another save or of the survivor before is kept on screen (user report);
-- the server sends this survivor's own contracts
function C.Reset() C.state={jobs={}};asked=-100;C.Sync(true) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() C.Reset() end) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() C.Reset() end) end
-- (1.0.12 A-Life reports) a radio call's answer: their words on screen and on the contract page
C.radio=nil
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(m,c,a)
 if m~=C.MODULE or c~='Radio' or type(a)~='table' then return end
 C.radio={id=a.id,text=tostring(a.text or ''),name=tostring(a.name or ''),at=now()}
 local p=getSpecificPlayer and getSpecificPlayer(0)
 if p and HaloTextHelper and HaloTextHelper.addText and C.radio.text~='' then pcall(HaloTextHelper.addText,p,C.radio.name..': '..C.radio.text) end
end) end
PRPGE_ALifeJobsClient=C
return C
