-- Survivor PDA 1.0.7: one scheduler for the whole mod (player report: a performance profiler showed Survivor PDA as
-- the most demanding of 150 mods). Every always-running job of the mod used to be its own game event handler - about
-- 38 on OnTick and 5 on OnPlayerUpdate, more in single player where client and server code share one game - so the
-- game crossed into Lua that many times every tick, even when there was nothing to do. Now the mod has ONE OnTick and
-- ONE OnPlayerUpdate handler; each job runs at its own rate (every = 1: every tick; 10: every tenth tick), jobs with
-- the same rate are spread over different ticks, and a failing job is reported once in console.txt and never stops
-- the others (after 20 failures in a row it is switched off).
-- T.Add(fn, every, name): a job for OnTick (fn receives what the event passes). Adding the same name again replaces it.
-- T.AddPlayer(fn, every, name): a job for OnPlayerUpdate (fn(player)), counted per player.
if PRPGE_Tick then return PRPGE_Tick end   -- one scheduler, whatever loads this file first
local T={jobs={},pjobs={},n=0,byName={},pbyName={},failed=0}
local seq=0
local function add(list,index,fn,every,name)
 if type(fn)~='function' then return nil end
 every=math.max(1,math.floor(tonumber(every) or 1));seq=seq+1;name=name or ('job'..seq)
 local job=index[name]
 if job then job.fn=fn;job.every=every;job.off=false;job.errors=0;return job end
 job={fn=fn,every=every,name=name,phase=seq%every,errors=0,off=false};index[name]=job;list[#list+1]=job
 return job
end
function T.Add(fn,every,name) return add(T.jobs,T.byName,fn,every,name) end
function T.AddPlayer(fn,every,name) return add(T.pjobs,T.pbyName,fn,every,name) end
local function fail(job,err)
 job.errors=job.errors+1;T.failed=T.failed+1
 if job.errors==1 then print('[Survivor PDA] tick job '..tostring(job.name)..' failed: '..tostring(err)) end
 if job.errors>=20 then job.off=true;print('[Survivor PDA] tick job '..tostring(job.name)..' switched off after 20 failures') end
end
function T.Run(...)
 local n=T.n+1;T.n=n
 local jobs=T.jobs
 for i=1,#jobs do
  local job=jobs[i]
  if not job.off and (job.every==1 or n%job.every==job.phase) then
   local ok,err=pcall(job.fn,...)
   if ok then job.errors=0 else fail(job,err) end
  end
 end
end
local counts=setmetatable({},{__mode='k'})
function T.RunPlayer(player)
 local jobs=T.pjobs;if #jobs==0 then return end
 local n=(counts[player] or 0)+1;counts[player]=n
 for i=1,#jobs do
  local job=jobs[i]
  if not job.off and (job.every==1 or n%job.every==job.phase) then
   local ok,err=pcall(job.fn,player)
   if ok then job.errors=0 else fail(job,err) end
  end
 end
end
if Events and Events.OnTick then Events.OnTick.Add(T.Run) end
if Events and Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(T.RunPlayer) end
PRPGE_Tick=T
return T
