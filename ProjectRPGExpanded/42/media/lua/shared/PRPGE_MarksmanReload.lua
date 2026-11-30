-- Project RPG Expanded: dedicated Build 42 per-character reload speed modifier.
-- B42 calls setReloadSpeed at action start, and getReloadTime divides by ReloadSpeed.
-- This covers firearm loading / magazines, unlike editing a weapon's static reloadTime.
local M=require 'PRPGE_MarksmanCore'
local V=require 'PRPGE_VanguardCore'
local installed=false
local warned=false
local function patch()
 if installed then return true end
 if not ISReloadWeaponAction then
  pcall(require,'TimedActions/ISReloadWeaponAction')
 end
 local cls=ISReloadWeaponAction
 if not cls or type(cls.setReloadSpeed)~='function' then return false end
 if cls._PRPGE_MARKSMAN_RELOAD_101 then installed=true;return true end
 local original=cls.setReloadSpeed
 cls.setReloadSpeed=function(character,rack)
  -- Vanilla initializes and updates the actual ReloadSpeed animation variable.
  local result=original(character,rack)
  if character and character.getVariableFloat and character.setVariable then
   local nodes=V.GetNodes(character);local tot=require('PRPGE_ReworkRuntime').Totals(nodes)   -- v0.10.89: every owned node
   local boost=0
   if not rack then boost=require('PRPGE_Balance').Field(tot.reloadSave or 0,nodes,'reloadSave') end
   -- 1.0.12 review: magazine handling (load / insert / eject / rack) through the same speed
   local mag=require('PRPGE_Balance').Field(tot.magazineTime or 0,nodes,'magazineTime')
   if type(mag)=='number' and mag>0 then boost=1-(1-boost)*(1-mag) end
   boost=math.min(boost,.75)
   if boost>0 then
    local ok,normal=pcall(function() return character:getVariableFloat('ReloadSpeed',1.0) end)
    if ok and type(normal)=='number' and normal>0 then
     -- A 10% reduction in duration requires speed x(1/0.9), not x1.10.
     local success,err=pcall(function()
      character:setVariable('ReloadSpeed',normal/(1-boost))
     end)
     if not success and not warned then
      warned=true
      print('[PRPGE Marksman] ReloadSpeed failed: '..tostring(err))
     end
    end
   end
  end
  return result
 end
 cls._PRPGE_MARKSMAN_RELOAD_101=true
 installed=true
 print('[PRPGE Marksman] B42 reload action integration active')
 return true
end
patch()
if Events and Events.OnGameStart then Events.OnGameStart.Add(patch) end
local count=0
if Events and Events.OnTick then
 local function retry()
  count=count+1
  if patch() or count>=600 then Events.OnTick.Remove(retry) end
 end
 Events.OnTick.Add(retry)
end
