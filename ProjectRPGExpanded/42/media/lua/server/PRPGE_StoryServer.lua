-- v0.10.104 (WIP): survivor main missions, server-authoritative. A survivor writes; the player answers
-- with one of three replies (1 positive, 2 neutral, 3 negative) before the time to answer runs out;
-- each reply leads to its own next mail after a delay, or to an end (completed / failed). A reply may
-- send items (taken from the inventory); an ending may carry a gift (claimed from the mail as usual).
-- No answer in time: the story's timeout mail and the mission fails. Stored per username in ModData
-- PRPGE_Story; the mails go through PRPGE_MailServer (sys 'Story'; your answers are in SENT).
-- v0.10.105: a silent step sends no mail (they died or were lost): the mission just fails then; the timeout is
-- silent too. The mails of a mission in progress cannot be deleted (Mail.Locked).
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local D=require 'PRPGE_StoryData'
local Mail=require 'PRPGE_MailServer'
local S={STORE='PRPGE_Story',KEEP=40}
-- 1.0.5: a step's hook (another module's function) runs when the step is reached: S.HOOKS[def.hook](user, mission, step)
S.HOOKS={}
-- v0.10.107: missions are no longer started at the start of the game: each survivor gets them at random (S.Schedule),
-- one at a time, each mission at most once, only when its own conditions fit (in-game day range, world danger stage,
-- time of day). A mission may never come in a game. S.AUTOSTART (nil) is only a test hook: that mission starts at once.
-- Replies come when the story says: an answer's 'at' is a time of day (dawn, next noon...), not a fixed delay;
-- a step with 'next' sends its mail and goes on by itself; each mail has its own urgency (crit).
S.AUTOSTART=nil
S.FIRST={8,40}     -- in-game hours before a survivor's first mission can come
S.GAP={30,96}      -- in-game hours of quiet after a mission ends
S.HOURLY=.10       -- once due, the chance each in-game hour that an eligible mission starts
local function roll() return ZombRandFloat and ZombRandFloat(0,1) or (ZombRand and ZombRand(10000)/10000) or .5 end
S.Roll=roll
local function between(r,a) return a[1]+(a[2]-a[1])*r end
function S.TimeOfDay()
 local ok,v=pcall(function() return getGameTime():getTimeOfDay() end)
 if ok and tonumber(v) then return tonumber(v) end
 local h=S.Hours();return h-math.floor(h/24)*24
end
function S.Stage()
 local ok,Danger=pcall(require,'RPG_Shared_WorldDanger')
 if not ok or type(Danger)~='table' or not Danger.stage then return 0 end
 local ok2,s=pcall(Danger.stage);return ok2 and tonumber(s) or 0
end
-- In-game hours until an answer's reply (or an automatic step): o.delay hours, or the next o.at o'clock that is at
-- least o.min hours away (Kahlua keeps the sign with %, so no modulo here).
function S.When(o,tod)
 if type(o)~='table' then return .1 end
 if o.at then local min=tonumber(o.min) or .5;local d=tonumber(o.at)-(tod or S.TimeOfDay());while d<min do d=d+24 end;return d end
 return tonumber(o.delay) or .1
end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
function S.Hours()
 local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end)
 return ok and tonumber(h) or 0
end
function S.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(S.STORE) or S._mem
 if not d then S._mem={};d=S._mem end
 d.users=d.users or {};d.next=tonumber(d.next) or 1
 return d
end
function S.User(d,u)
 local b=d.users[u];if not b then b={list={},started={}};d.users[u]=b end
 b.list=b.list or {};b.started=b.started or {}
 return b
end
local function online()
 local set={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then set[user(p)]=p end;return set end
 if getOnlinePlayers then
  local ok,list=pcall(getOnlinePlayers)
  if ok and list then for i=0,list:size()-1 do local o=list:get(i);local u=user(o);if u~='' then set[u]=o end end end
 end
 return set
end
-- What the client gets for one mission (plain fields only).
local function view(m)
 local log={};for i,e in ipairs(m.log or {}) do log[i]={step=e.step,c=e.c,h=e.h,late=e.late,silent=e.silent} end
 return {mid=m.mid,st=m.st,step=m.step,state=m.state,h0=m.h0,h1=m.h1,due=m.due,waiting=m.wait~=nil,wat=m.wait and m.wait.at or nil,mail=m.mail,log=log,ending=m.ending,vars=m.vars}
end
S.View=view
function S.List(u)
 local b=S.Data().users[u];local out={}
 for _,m in ipairs(b and b.list or {}) do out[#out+1]=view(m) end
 return out
end
local function push(u,m)
 local p=online()[u];if p then Mail.Reply(p,'StoryUpd',{m=view(m)}) end
end
-- Send a step's mail; an ending closes the mission.
function S.SendStep(u,m,step)
 local story=D.STORIES[m.st];local def=story and story.steps[step];if not def then return nil end
 local now=S.Hours()
 local fields={sys='Story',fn=tostring(m.vars and m.vars.from or story.from or 'SURVIVOR.NET'),st=m.st,step=step,mid=m.mid,fx=def.fx,crit=def.crit or nil,v=m.vars}   -- 1.0.5: vars
 if def.gift then local g={};for i,x in ipairs(def.gift) do g[i]={t=x.t,n=x.n} end;fields.gift=g end
 local mail=nil
 if not def.silent then mail=Mail.SystemMail(u,fields) end
 m.step=step;m.mail=mail and mail.id or m.mail;m.wait=nil
 m.log[#m.log+1]={step=step,h=now,silent=def.silent or nil}
 if def.hook and type(S.HOOKS[def.hook])=='function' then local ok,e=pcall(S.HOOKS[def.hook],u,m,step);if not ok then print('[Survivor PDA][Story] '..tostring(e)) end end   -- 1.0.5
 if def.finish then
  m.state=def.finish;m.h1=now;m.due=nil;m.ending=step
  if not story.manual then S.User(S.Data(),u).nextAt=now+between(roll(),S.GAP) end   -- v0.10.107: a quiet spell before the next mission (1.0.5: not after a faction mission)
 elseif def.next then m.due=nil;m.wait={to=m.redir or def.next.to,at=now+S.When(def.next)};m.redir=nil   -- 1.0.12: a hook may send the story elsewhere   -- v0.10.107: goes on by itself
 else m.due=now+(tonumber(def.wait) or 1) end
 push(u,m)
 return mail
end
function S.Start(u,st,vars)   -- 1.0.5: vars = plain fields of this mission (a sender's name...) for its texts
 local story=D.STORIES[st];if not story or type(u)~='string' or u=='' or not Mail.Enabled() then return nil end
 local d=S.Data();local b=S.User(d,u)
 local m={mid=d.next,st=st,state='active',h0=S.Hours(),log={}};d.next=d.next+1
 if type(vars)=='table' then local v={};for k,x in pairs(vars) do if type(k)=='string' and (type(x)=='string' or type(x)=='number') then v[k]=x end end;m.vars=v end
 b.list[#b.list+1]=m;b.started[st]=(b.started[st] or 0)+1
 -- the oldest finished missions go first when the record is full
 while #b.list>S.KEEP do local drop;for i,x in ipairs(b.list) do if x.state~='active' then drop=i;break end end;if not drop then break end;table.remove(b.list,drop) end
 S.SendStep(u,m,story.start)
 return m
end
local function find(b,mid) for _,m in ipairs(b and b.list or {}) do if m.mid==mid then return m end end end
S.Find=find
-- The player's answer: c = 1 (positive), 2 (neutral) or 3 (negative).
function S.Answer(p,args)
 local u=user(p);if u=='' then return 'Failed' end
 local d=S.Data();local b=d.users[u];local m=find(b,tonumber(args.mid))
 if not m or m.state~='active' then return 'StoryGone' end
 local story=D.STORIES[m.st];local def=story and story.steps[m.step]
 local c=math.floor(tonumber(args.c) or 0)
 if not def or not def.opts or not def.opts[c] or args.step~=m.step or m.wait then return 'StoryGone' end
 local now=S.Hours()
 if m.due and now>m.due then return 'StoryLate' end
 local need=def.need and def.need[c]
 if need and not Mail.TakeGift(p,need) then return Mail.Kept and Mail.Kept() and 'ItemsKept' or 'StoryMissing' end
 local opt=def.opts[c]
 m.log[#m.log].c=c;m.log[#m.log].ah=now
 m.wait={to=opt.to,at=now+S.When(opt)};m.due=nil   -- v0.10.107: when the story says (a delay or a time of day)
 -- the answer in the mail it answers, and a copy in SENT
 local md=Mail.Data();local box=Mail.Box(md,u)
 for _,x in ipairs(box.inbox) do if x.id==m.mail then x.ans=c;x.r=true end end
 local s={id=md.next,f=u,fn=box.name,to='',tn=tostring(story.from or ''),s='',b='',h=now,sys='StoryReply',st=m.st,step=m.step,c=c,mid=m.mid,r=true};md.next=md.next+1
 box.sent[#box.sent+1]=s
 while #box.sent>(Mail.SENT or 50) do table.remove(box.sent,1) end
 Mail.Reply(p,'Sent',{m=s})
 Mail.Reply(p,'StoryUpd',{m=view(m),mail=m.mail,ans=c})
 return 'StorySent'
end
-- Every in-game minute: replies that are due arrive, unanswered mails run out.
-- v0.10.107: can this mission start now? (day range, world danger stage - any with the danger off -, time of day)
function S.Eligible(story,now,stage,tod)
 local day=math.floor(now/24)+1
 if story.minDay and day<story.minDay then return false end
 if story.maxDay and day>story.maxDay then return false end
 if story.stages and (stage or 0)>0 then local ok=false;for _,s in ipairs(story.stages) do if s==stage then ok=true end end;if not ok then return false end end
 if story.hours then
  local a,b=story.hours[1],story.hours[2]
  if a<=b then if tod<a or tod>=b then return false end elseif tod<a and tod>=b then return false end
 end
 return true
end
function S.Active(b,all) for _,m in ipairs(b.list) do local s=D.STORIES[m.st];if m.state=='active' and (all or not (s and s.manual)) then return m end end end   -- 1.0.5: faction missions (manual) do not hold survivor missions back
-- v0.10.107: at most one mission at a time; once due, each in-game hour a chance that one that fits starts (weighted).
function S.Schedule(u,b,now)
 if not Mail.Enabled() then return nil end
 if not b.nextAt then b.nextAt=now+between(roll(),S.FIRST);return nil end
 if now<b.nextAt or S.Active(b) then return nil end
 local hr=math.floor(now);if b.rollH==hr then return nil end;b.rollH=hr
 if roll()>=S.HOURLY then return nil end
 local stage,tod=S.Stage(),S.TimeOfDay();local ids,total={},0
 for id,st in pairs(D.STORIES) do if not b.started[id] and not st.manual and S.Eligible(st,now,stage,tod) then ids[#ids+1]=id end end   -- 1.0.5: manual = started by another module only
 if #ids==0 then return nil end
 table.sort(ids);for _,id in ipairs(ids) do total=total+(D.STORIES[id].weight or 1) end
 local r=roll()*total
 for _,id in ipairs(ids) do r=r-(D.STORIES[id].weight or 1);if r<0 then return S.Start(u,id) end end
 return S.Start(u,ids[#ids])
end
function S.Tick()
 if not Mail.Enabled() then return end
 local d=S.Data();local now=S.Hours()
 for u in pairs(online()) do
  local b=S.User(d,u)
  if S.AUTOSTART and not b.started[S.AUTOSTART] then S.Start(u,S.AUTOSTART) end
  S.Schedule(u,b,now)
  for _,m in ipairs(b.list) do
   if m.state=='active' then
    if m.wait and now>=m.wait.at then S.SendStep(u,m,m.wait.to)
    elseif m.due and now>m.due then
     m.log[#m.log].late=true
     S.SendStep(u,m,D.STORIES[m.st].timeout or 'timeout')
    end
   end
  end
 end
end
-- v0.10.105: a mission's mails (received and your answers) stay while it is in progress.
function S.InProgress(u,mid)
 local b=S.Data().users[u];local m=find(b,tonumber(mid));return m~=nil and m.state=='active'
end
Mail.Locked=function(m)
 if type(m)~='table' or not m.mid or (m.sys~='Story' and m.sys~='StoryReply') then return false end
 return S.InProgress(m.sys=='Story' and m.to or m.f,m.mid)
end
Mail.EXTRA=Mail.EXTRA or {}
Mail.EXTRA.StorySync=function(p)
 local u=user(p);if u=='' then return end
 local b=S.User(S.Data(),u)
 Mail.Reply(p,'Story',{list=S.List(u),now=S.Hours()})
end
Mail.EXTRA.StoryAnswer=function(p,a)
 local code=S.Answer(p,a)
 Mail.Reply(p,'Result',{ok=code=='StorySent',code=code,op='StoryAnswer'})
end
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(function() if isClient and isClient() then return end;local ok,err=pcall(S.Tick);if not ok then print('[PRPGE Story] '..tostring(err)) end end) end
PRPGE_StoryServer=S
return S
