local S=require 'PRPGE_Settings'
local M={MODULE='PRPGESettings',STORE='PRPGE_WorldSettings36'}
local function authority() return not (isClient and isClient()) end
function M.CanEdit(p)
 if not authority() then return false end
 if not (isServer and isServer()) and not (isMultiplayer and isMultiplayer()) then return true end
 if not p then return false end
 -- 1.0.12: like the game's own admin screens (a renamed admin role counts too): shared/PRPGE_AdminRole.lua
 local okR,R=pcall(require,'PRPGE_AdminRole');if okR and type(R)=='table' and R.IsAdmin then return R.IsAdmin(p) end
 if p.getAccessLevel and tostring(p:getAccessLevel() or ''):lower()=='admin' then return true end
 local ok,r=pcall(function() local role=p:getRole();return role~=nil and role:hasAdminPower()==true end)
 return ok and r==true
end
-- Survivor PDA 1.0.5: the world keeps only the settings changed in the PDA window (saved.values) and the sandbox value
-- each one replaced (saved.sandbox). An override whose sandbox value was edited since, or that equals the sandbox, is
-- dropped: the newer change wins. Worlds saved before 1.0.5 stored every setting: their values still at the default
-- are dropped once (they follow the sandbox again); values changed in the PDA stay.
function M.Clean(saved)
 if type(saved.values)~='table' then saved.values={} end
 if type(saved.sandbox)~='table' then saved.sandbox={} end
 local legacy=saved.form~=2
 local keys={};for k in pairs(saved.values) do keys[#keys+1]=k end
 for _,k in ipairs(keys) do
  local d=S.BY_KEY[k];local v=saved.values[k];local sb=d and S.Sandbox(k)
  local drop=not d or d.panel==false or not S.Valid(d,v) or S.Same(v,sb)
  if not drop and legacy and S.Same(v,d.default) then drop=true end
  if not drop and not legacy and saved.sandbox[k]~=nil and not S.Same(saved.sandbox[k],sb) then drop=true end
  if drop then saved.values[k]=nil;saved.sandbox[k]=nil elseif saved.sandbox[k]==nil then saved.sandbox[k]=sb end
 end
 local old={};for k in pairs(saved.sandbox) do if saved.values[k]==nil then old[#old+1]=k end end
 for _,k in ipairs(old) do saved.sandbox[k]=nil end
 saved.form=2
 return saved
end
function M.Load()
 if not authority() or not ModData or not ModData.getOrCreate then return end
 local saved=M.Clean(ModData.getOrCreate(M.STORE))
 S.Accept(saved.values,math.max(S.revision,tonumber(saved.revision) or 0))
end
-- 1.0.5: store the settings an admin changed (changes: key -> value, already checked); unchanged ones are skipped,
-- one set back to its sandbox value follows the sandbox again
function M.Commit(changes)
 if not ModData or not ModData.getOrCreate then return false end
 local saved=M.Clean(ModData.getOrCreate(M.STORE))
 for k,v in pairs(changes) do
  local d=S.BY_KEY[k]
  if d and d.panel~=false and S.Valid(d,v) and not S.Same(v,S.Raw(k)) then
   local sb=S.Sandbox(k)
   if S.Same(v,sb) then saved.values[k]=nil;saved.sandbox[k]=nil else saved.values[k]=v;saved.sandbox[k]=sb end
  end
 end
 local revision=S.revision+1;saved.revision=revision
 return S.Accept(saved.values,revision)
end
-- v0.10.100: PDA access per survivor (PDA signal and each tab), set by an admin for one player; the world
-- value (ALL) applies to everyone else. A player's own value wins over the world value.
M.ACCESS='PRPGE_PDAAccessUsers'
local function users()
 if not ModData or not ModData.getOrCreate then return {} end
 local s=ModData.getOrCreate(M.ACCESS);if type(s.users)~='table' then s.users={} end;return s.users
end
local function uname(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
function M.AccessFor(n)
 local u=users()[tostring(n or '')];local out={}
 if type(u)=='table' then for k,v in pairs(u) do if type(v)=='boolean' and S.BY_KEY[k] then out[k]=v end end end
 return out
end
function M.SetAccess(n,key,on) local all=users();n=tostring(n or '');if n=='' or not S.BY_KEY[key] then return false end;all[n]=all[n] or {};all[n][key]=on;return true end
function M.ClearAccess(key) for _,u in pairs(users()) do if type(u)=='table' then u[key]=nil end end end
function M.AllAccess() local out={};for n in pairs(users()) do local a=M.AccessFor(n);for _ in pairs(a) do out[n]=a;break end end;return out end   -- (1.0.12 report: no next())
local function respond(p,error)
 local a={values=S.Snapshot(),revision=S.revision,admin=M.CanEdit(p)==true,error=error,access=M.AccessFor(uname(p))}
 if a.admin then a.users=M.AllAccess() end
 if not (isServer and isServer()) and not (isMultiplayer and isMultiplayer()) then
  if triggerEvent then triggerEvent('OnServerCommand',M.MODULE,'Snapshot',a) end
 elseif p and sendServerCommand then sendServerCommand(p,M.MODULE,'Snapshot',a) end
end
function M.Handle(p,command,args)
 if not authority() or not p then return end
 if command=='Get' then respond(p);return end
 if command~='Apply' then return end
 if not M.CanEdit(p) then respond(p,'ConfigDenied');return end
 -- 1.0.10: a console that sends only what it changed is merged onto the current values (never refused for an old revision:
 -- a second quick change, or another admin's change, no longer throws the first one away)
 if type(args)~='table' or (args.revision~=S.revision and args.changed~=true) then respond(p,'ConfigChanged');return end
 local patch=args.values
 if type(patch)~='table' then respond(p,'ConfigInvalid');return end
 local count=0
 for key,v in pairs(patch) do
  count=count+1;local d=S.BY_KEY[key]
  if count>#S.DEFS or not d or not S.Valid(d,v) then respond(p,'ConfigInvalid');return end
 end
 if not M.Commit(patch) then respond(p,'ConfigInvalid');return end   -- 1.0.5: only the changed settings are stored
 -- Send every client the effective rules, with permissions checked separately.
 respond(p,'ConfigSaved')
 -- v0.10.72: the skill tree switch applies to everyone at once.
 if PRPGE_FeaturesServer and PRPGE_FeaturesServer.Everyone then pcall(PRPGE_FeaturesServer.Everyone,PRPGE_FeaturesServer.Check) end
 if isServer and isServer() and getOnlinePlayers then
  local players=getOnlinePlayers()
  for i=0,players:size()-1 do local other=players:get(i);if other~=p then respond(other) end end
 end
end
if Events then
 if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(M.Load) end
 if Events.OnGameStart then Events.OnGameStart.Add(M.Load) end
 if Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,p,args) if module==M.MODULE then M.Handle(p,command,args) end end) end
end
M.Respond=function(p) respond(p) end   -- v0.10.100
PRPGE_SP_Settings=function(p,command,args)
 if (isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer()) then return false end
 M.Load();M.Handle(p,command,args);return true
end
return M
