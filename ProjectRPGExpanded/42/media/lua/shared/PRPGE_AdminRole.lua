-- Survivor PDA 1.0.12 (Workshop reports: some admins had no admin panel key in their PDA): who is an admin of a
-- multiplayer server. Before, only a role NAMED "admin" or a role holding every cheat capability (Role.hasAdminPower)
-- counted - a server whose admin role has another name (in the server's own language, "Owner", ...) and lacks one cheat
-- was never an admin. Now, like the game's own admin screens: a role allowed to change the server options or the
-- sandbox options (Capability.ChangeAndReloadServerOptions / SandboxOptions), the game's default admin role, a role
-- named admin, or the full admin power. Moderators, GMs and players stay out. Single player: always.
local R={}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function q(f) local ok,v=pcall(f);return ok and v==true end
function R.IsAdmin(p)
 if single() then return true end
 if not p then return false end
 local okR,role=pcall(function() return p:getRole() end);if not okR then role=nil end
 if role then
  if Capability and q(function() return role:hasCapability(Capability.ChangeAndReloadServerOptions) end) then return true end
  if Capability and q(function() return role:hasCapability(Capability.SandboxOptions) end) then return true end
  if Roles and q(function() local a=Roles.getDefaultForAdmin();return a~=nil and tostring(a:getName())==tostring(role:getName()) end) then return true end
  if q(function() return role:hasAdminPower() end) then return true end
 end
 local okA,lvl=pcall(function() return p:getAccessLevel() end)
 return okA and tostring(lvl or ''):lower()=='admin'
end
PRPGE_AdminRole=R
return R
