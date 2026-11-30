-- Survivor PDA 1.0.10 (player report: the Dimensional Vault stopped opening, from its node and its key): a vault
-- window that was hidden instead of closed left the vault with an instance nobody could see, and opening it only
-- brought that hidden window forward. A hidden or removed window is closed first, so a fresh one opens.
local UI=require 'RPG_Client_DimensionalVaultUI'
local M={}
function M.Shown(w)
 local vis=false;pcall(function() vis=w:isVisible()==true end)
 if vis and UIManager and UIManager.getUI and w.javaObject then
  local ok,l=pcall(UIManager.getUI)
  if ok and l then local ok2,c=pcall(function() return l:contains(w.javaObject) end);if ok2 and c==false then vis=false end end
 end
 return vis
end
if type(UI)=='table' and UI.open and not UI._PRPGE_OPEN_110 then
 UI._PRPGE_OPEN_110=true
 local open=UI.open
 UI.open=function(player,...)
  local w=UI.instance
  if w and not M.Shown(w) then pcall(function() w:removeFromUIManager() end);if UI.instance==w then UI.instance=nil end end
  return open(player,...)
 end
end
return M
