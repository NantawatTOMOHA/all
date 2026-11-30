-- 1.0.12 compat: Minidoracat UI Library (Workshop 3789836701, mod id MinidoracatUIFor42) - its Family Toolbar (dock).
-- Only while that mod is active. The player HUD card brings itself above invisible elements over it and takes a
-- press there (C.Front / C.Poll); the toolbar draws its own background with background=false and is not a class
-- the card knows, so a card moved under the toolbar could take its clicks. Every MinidoracatUI element counts as
-- a window you can see: the card leaves its clicks to it. Without the mod nothing is changed.
local Compat=require 'PRPGE_Compat'
local M={}
M.ID='MinidoracatUIFor42'
M.PREFIX='MinidoracatUI'
function M.Is(t)
 local ok,ty=pcall(function() return t.Type end)
 return ok and type(ty)=='string' and string.sub(ty,1,#M.PREFIX)==M.PREFIX
end
function M.Apply()
 if M.done or not Compat.Active(M.ID) then return false end
 local ok,C=pcall(require,'PRPGE_PlayerCard')
 if not ok or type(C)~='table' or type(C.Visible)~='function' then return false end
 M.done=true
 local base=C.Visible
 C.Visible=function(t)
  if type(t)=='table' and M.Is(t) then return true end
  return base(t)
 end
 return true
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(M.Apply) end
return M
