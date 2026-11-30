-- World-scoped overrides; only SettingsServer commits changes. No player save
-- data or prestige reset can replace the world's rules.
local S={DEFS=require 'PRPGE_SettingsData',BY_KEY={},values={},revision=0}
-- v0.10.100: this survivor's own PDA access (set by an admin) and, for admins, everyone's (synced by the server)
S.user={};S.users={}
for _,d in ipairs(S.DEFS) do S.BY_KEY[d.key]=d end
function S.Valid(d,v)
 if type(d.default)=='boolean' then return type(v)=='boolean' end
 if type(v)~='number' or v~=v or v==math.huge or v==-math.huge then return false end
 if v<d.min or v>d.max then return false end
 -- v0.10.72: decimals only where the setting says so (multipliers, XP per action).
 if not d.decimal and v~=math.floor(v) then return false end
 return true
end
-- (1.0.12) settings that move to a new default only together (oldWith): each of them still its old default in the
-- sandbox, none set in the PDA window
function S.OldOk(d)
 if not d.oldWith then return true end
 for _,k in ipairs(d.oldWith) do
  local d2=S.BY_KEY[k]
  if d2 then
   if S.values and S.values[k]~=nil then return false end
   local g=SandboxVars and SandboxVars[d2.native and 'RPGSkillTree' or 'ProjectRPGExpanded'];local w=g and g[d2.native or k]
   if w~=nil and not (type(w)=='number' and d2.old and math.abs(w-d2.old[1])<1e-6) then return false end
  end
 end
 return true
end
-- Survivor PDA 1.0.5: the sandbox value of a setting (else its default), whatever the PDA window stored.
function S.Sandbox(key)
 local d=S.BY_KEY[key];if not d then return nil end
 local group=SandboxVars and SandboxVars[d.native and 'RPGSkillTree' or 'ProjectRPGExpanded']
 local v=group and group[d.native or key]
 -- v0.10.71: a world created with an earlier default (sandbox) gets the current default.
 if type(v)=='number' and d.old and S.OldOk(d) then for _,o in ipairs(d.old) do if math.abs(v-o)<1e-6 then v=d.default end end end
 -- Sandbox doubles of whole-number settings arrive as 3.0: accept them.
 if type(v)=='number' and not d.decimal and math.abs(v-math.floor(v+.5))<1e-6 then v=math.floor(v+.5) end
 if not S.Valid(d,v) then v=d.default end
 return v
end
function S.Same(a,b) if type(a)=='number' and type(b)=='number' then return math.abs(a-b)<1e-6 end;return a==b end
-- The stored value (PDA override, else sandbox, else default), what the settings page edits.
function S.Raw(key)
 local d=S.BY_KEY[key];if not d then return nil end
 -- Settings kept out of the in-game window (panel=false) always come from the sandbox.
 local v=nil;if d.panel~=false then v=S.values[key] end
 if v==nil or not S.Valid(d,v) then v=S.Sandbox(key) end
 return v
end
-- The value the game uses: a feature that needs another one is off while that one is off
-- (no skill tree: no prestige, no specializations; no mail: no survivor mail).
function S.Get(key)
 local d=S.BY_KEY[key];if not d then return nil end
 local v=S.Raw(key)
 if d.needs and not S.Get(d.needs) then
  if type(d.default)=='boolean' then return false end
  if d.choices then return d.min end
 end
 return v
end
-- Number setting as a multiplier / amount (never nil).
function S.Num(key,default)
 local v=tonumber(S.Get(key));if v==nil then return default end;return v
end
function S.Snapshot()
 local t={};for _,d in ipairs(S.DEFS) do t[d.key]=S.Raw(d.key) end;return t
end
function S.Accept(values,revision)
 if type(values)~='table' or type(revision)~='number' or revision~=revision or revision==math.huge or revision<0 or revision~=math.floor(revision) or revision<S.revision then return false end
 local clean={}
 -- 1.0.5: a partial set is fine (the server keeps only the settings changed in the PDA window, the rest follow the
 -- sandbox; clients get every value); each value given must be valid
 for _,d in ipairs(S.DEFS) do local v=values[d.key];if v~=nil then if not S.Valid(d,v) then return false end;clean[d.key]=v end end
 S.values=clean;S.revision=revision
 if PRPGE_NodePower then pcall(PRPGE_NodePower.Apply) end   -- v0.10.87: node power follows the settings
 return true
end
function S.PurchaseAllowed(id)
 if not S.Get('SkillTreeEnabled') then return false end
 if not S.Get('SpecializationsEnabled') then
  if tostring(id):find('_HY_',1,true) or require('PRPGE_HybridFeatures').DEFS[id] then return false end
 end
 if not S.Get('PrestigeEnabled') and tostring(id):find('_PP_',1,true) then return false end
 return true
end
return S
