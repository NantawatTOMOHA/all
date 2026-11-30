-- Shared memoization. Validate membership once per engine tick, then reuse
-- results until a purchase/reset/sync or a real membership change occurs.
local C={epoch=0,serial=0,stats={checks=0,builds=0}}
local entries=setmetatable({}, {__mode='k'})
local empty={}
function C.Tick() C.epoch=C.epoch+1 end
-- v0.10.87: every memo, for every survivor (node power changed the values themselves).
function C.Clear() for _,e in pairs(entries) do e.memo={} end;C.Tick() end
function C.Invalidate(nodes)
 if type(nodes)=='table' then entries[nodes]=nil else C.Tick() end
end
function C.Entry(nodes)
 nodes=type(nodes)=='table' and nodes or empty
 local entry=entries[nodes]
 if not entry then
  C.serial=C.serial+1;entry={uid=C.serial,version=0,epoch=-1,members={},memo={}}
  entries[nodes]=entry
 end
 if entry.epoch~=C.epoch then
  local changed=false
  for id,on in pairs(nodes) do
   local value=on==true
   if entry.members[id]~=value then changed=true;entry.members[id]=value end
  end
  for id,on in pairs(entry.members) do
   if on and nodes[id]~=true then changed=true;entry.members[id]=false end
  end
  if changed then entry.version=entry.version+1;entry.memo={} end
  entry.epoch=C.epoch;C.stats.checks=C.stats.checks+1
 end
 return entry
end
function C.Memo(nodes,key,build)
 local entry=C.Entry(nodes)
 if entry.memo[key]==nil then entry.memo[key]=build();C.stats.builds=C.stats.builds+1 end
 return entry.memo[key]
end
function C.Copy(source)
 local out={};for k,v in pairs(source) do out[k]=v end;return out
end
if Events and Events.OnTick then require('PRPGE_Tick').Add(C.Tick,1,'NodeCache') end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module=='RPGSkillTree' and command=='PushState' and type(args)=='table' and type(args.state)=='table' then C.Invalidate(args.state.nodes) end
end) end
return C
