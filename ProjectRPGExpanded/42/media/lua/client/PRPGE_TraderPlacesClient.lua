-- Survivor PDA 1.0.11: trader jobs on real places, on the PDA (server/PRPGE_TraderPlaces decides everything).
-- The place in words (the kind of building in the reader's language, its town when Project A-Life names one), how far
-- and which way from where you stand, the job's goal with its place, and which job the HUD tracker follows (PDA pref
-- trtrack = its mid; following one A-Life contract or one trader job at a time).
local TC=require 'PRPGE_TradersClient'
local PDA=require 'PRPGE_PDA'
local PC={PLACED={scout=true,recover=true}}   -- (1.0.12, user) trader kill / survive jobs are not on places
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);while i do s=s:sub(1,i-1)..tostring(v)..s:sub(j+1);i,j=string.find(s,'['..k..']',i+#tostring(v),true) end;return s end
function PC.Label(m)
 local pl=type(m)=='table' and m.place;if type(pl)~='table' then return '' end
 local s=T('ALJ_site_'..tostring(pl.site),tostring(pl.site))
 if pl.town and pl.town~='' then s=s..', '..pl.town end
 return s
end
function PC.From(m)
 local pl=type(m)=='table' and m.place;local p=getSpecificPlayer and getSpecificPlayer(0);if not (type(pl)=='table' and p) then return nil end
 local ok,px,py=pcall(function() return p:getX(),p:getY() end);if not ok then return nil end
 local dx,dy=pl.x-px,pl.y-py;local d=math.sqrt(dx*dx+dy*dy)
 local dirs={'E','SE','S','SW','W','NW','N','NE'};local i=math.floor(math.atan2(dy,dx)/(math.pi/4)+.5);i=i-math.floor(i/8)*8
 return d,dirs[i+1],dx,dy
end
function PC.Dist(d) if not d then return '' end;if d<1000 then return tostring(math.floor(d))..' m' end;return string.format('%.1f km',d/1000) end
function PC.Where(m)
 local d,dir=PC.From(m);local s=PC.Label(m)
 if d then s=s..'   '..PC.Dist(d)..' '..T('ALJP_dir_'..dir,dir) end
 return s
end
-- what to do, with the place once there is one (an offer: a place near you, picked when you accept)
function PC.Goal(m)
 local k=m.kind;local n=tonumber(m.n) or 0
 if not PC.PLACED[k] then return nil end
 local at=type(m.place)=='table'
 if k=='survive' and not at then n=math.max(3,math.min(6,2+math.floor(n/24+.5))) end   -- (1.0.12) the waves it will be (server rule)
 local key=({kill='MisGoalKill',survive='MisGoalHold',scout='MisGoalScout',recover='MisGoalRecover'})[k]..(at and 'At' or 'Near')
 local fb=({kill='Kill [N] zombies near [PLACE]',survive='Hold out [N] hours near [PLACE]',scout='Reach [PLACE] and look around',recover='Find [ITEM] at [PLACE] and bring it back'})[k]
 local s=T(key,fb);s=sub(s,'N',n);s=sub(s,'ITEM',m.item and TC.ItemName(m.item) or '');s=sub(s,'PLACE',at and PC.Label(m) or '')
 return s
end
local goal=TC.MissionGoal
TC.MissionGoal=function(m,...) local s=PC.Goal(m);if s then return s end;return goal(m,...) end
-- the HUD line: what and where, with the count
function PC.HudGoal(m)
 local s=T('TRH_'..tostring(m.kind),tostring(m.kind))..': '..PC.Label(m)
 if m.kind=='survive' and type(m.place)=='table' and m.dv==1 then   -- (1.0.12) the defence: the wave, its kills, the next one
  local w=m.wv;local held=tonumber(m.held) or 0;local x
  if type(w)=='table' then x=T('TRW_wave','Wave [W] / [N]: [G] / [K] down');x=sub(sub(sub(sub(x,'W',held+1),'N',m.n or 0),'G',w.got or 0),'K',w.need or 0)
  elseif m.wnext then x=T('TRW_next','Next wave coming - [W] / [N] held');x=sub(sub(x,'W',held),'N',m.n or 0)
  else x=T('TRW_go','Go there: the first wave comes when you arrive') end
  return s..'  -  '..x
 end
 if m.kind=='kill' or m.kind=='survive' then s=s..'  -  '..tostring(m.progress or 0)..' / '..tostring(m.n or 0) end
 return s
end
-- tracking (one at a time with the A-Life contracts: PRPGE_ALifeJobsHUD)
function PC.TrackedId() return tonumber(PDA.Pref and PDA.Pref('trtrack')) or 0 end
function PC.Track(mid)
 if not PDA.SetPref then return end
 local on=PC.TrackedId()==mid
 PDA.SetPref('trtrack',on and 0 or mid);if not on then PDA.SetPref('jobtrack',0) end
end
function PC.Job()
 local id=PC.TrackedId();if id<=0 then return nil end
 for _,m in ipairs(TC.state and TC.state.active or {}) do if m.mid==id and type(m.place)=='table' then return m end end
 return nil
end
-- a placed job just accepted is followed at once (the jobs you had when the session started count as seen)
PC.seen=nil
function PC.Auto()
 local act=TC.state and TC.state.active;if type(act)~='table' then return end
 if PC.seen==nil then PC.seen={};for _,m in ipairs(act) do PC.seen[m.mid]=true end;return end
 for _,m in ipairs(act) do if not PC.seen[m.mid] then PC.seen[m.mid]=true;if type(m.place)=='table' and PDA.SetPref then PDA.SetPref('trtrack',m.mid);PDA.SetPref('jobtrack',0) end end end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() PC.seen=nil;require('PRPGE_Tick').Add(function() pcall(PC.Auto) end,30,'TraderPlacesAuto') end) end
PRPGE_TraderPlacesClient=PC
return PC
