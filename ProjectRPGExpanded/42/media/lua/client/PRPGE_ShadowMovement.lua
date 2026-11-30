local Balance=require 'PRPGE_Balance'
-- Shadow XII (v0.9.9) running-only movement & endurance adjustments.
-- Experimental Build 42.21 hook: per-frame speedMod while actually running.
-- Do not use getRunSpeedModifier(): it is read-only in the public interface.
-- SpeedMod is restored to the pre-Shadow value on stop, death, or reset.
local S=require 'PRPGE_ShadowCore'
local V=require 'PRPGE_VanguardCore'
local records=require('PRPGE_PlayerTables').New('ShadowMovement.records')   -- v0.10.86
local warned={}
local EPS=.0002
local function safeNumber(fn)
  local ok,value=pcall(fn)
  if ok and type(value)=='number' and value==value then return value end
end
local function warnOnce(id,err)
  if not warned[id] then
    print('[PRPGE Shadow movement] '..id..': '..tostring(err))
    warned[id]=true
  end
end
local function isLocal(player)
  if not player or not player.isLocalPlayer then return false end
  local ok,result=pcall(function() return player:isLocalPlayer() end)
  return ok and result==true
end
local function getRecord(player)
  local r=records[player]
  if not r then r={};records[player]=r end
  return r
end
local function restore(player,r)
  if not r.speedApplied then return end
  local speed=safeNumber(function() return player:getSpeedMod() end)
  if speed and r.lastApplied and math.abs(speed-r.lastApplied)<EPS and r.speedBaseline then
    local ok,err=pcall(function() player:setSpeedMod(r.speedBaseline) end)
    if not ok then warnOnce('speed restore',err) end
  end
  r.speedApplied=nil
  r.lastApplied=nil
  r.speedBaseline=nil
end
local function tick(player)
  if not isLocal(player) then return end
  local r=getRecord(player)
  if (player.isDead and player:isDead()) then restore(player,r);r.lastEndurance=nil;return end
  local bonus=require('PRPGE_ReworkRuntime').TotalsShared(V.GetNodes(player))   -- v0.10.89: every owned node (1.0.4: read only)
  -- Survivor PDA 1.0.4: without a running bonus there is nothing to do this frame (no engine reads)
  if (bonus.runSpeed or 0)<=0 and (bonus.runningEnduranceSave or 0)<=0 then restore(player,r);r.lastEndurance=nil;return end
  local running=S.IsRunning(player)
  if running and (bonus.runSpeed or 0)>0 and player.getSpeedMod and player.setSpeedMod then
    local speed=safeNumber(function() return player:getSpeedMod() end)
    if speed and speed>0 then
      if not r.speedApplied or math.abs(speed-(r.lastApplied or 0))>=EPS then
        -- A different mod or the engine may have modified speed; adopt its current value.
        r.speedBaseline=speed
        local scaled=math.min(2.0,speed*(1+Balance.Limited(bonus.runSpeed,require('PRPGE_VanguardCore').GetNodes(player),'RUN_SPEED_CAP','runSpeed')))
        local ok,err=pcall(function() player:setSpeedMod(scaled) end)
        if ok then r.speedApplied=true;r.lastApplied=scaled
        else warnOnce('speed apply',err) end
      end
    end
  else
    restore(player,r)
  end
  -- Running endurance loss saved only while running and not melee-attacking.
  -- On initial update record a baseline; never give an instant endurance refill.
  if not CharacterStat or not CharacterStat.ENDURANCE or not player.getStats then return end
  local stats=player:getStats()
  local current=safeNumber(function() return stats:get(CharacterStat.ENDURANCE) end)
  if not current then return end
  local attacking=false
  if player.isActuallyAttackingWithMeleeWeapon then
    local ok,result=pcall(function() return player:isActuallyAttackingWithMeleeWeapon() end)
    attacking=ok and result==true
  end
  local reduction=bonus.runningEnduranceSave or 0
  if running and not attacking and reduction>0 and r.lastEndurance and current<r.lastEndurance then
    local consumed=r.lastEndurance-current
    local corrected=math.min(1,current+consumed*Balance.Limited(reduction,require('PRPGE_VanguardCore').GetNodes(player),'RUN_ENDURANCE_CAP','runningEnduranceSave'))
    local ok,err=pcall(function() stats:set(CharacterStat.ENDURANCE,corrected) end)
    if ok then current=corrected else warnOnce('run endurance',err) end
  end
  r.lastEndurance=current
end
if Events and Events.OnPlayerUpdate then require('PRPGE_Tick').AddPlayer(tick,1,'ShadowMovement') end
-- In MP: local player applies movement, so do not duplicate speed modifiers server-side.
print('[PRPGE Shadow] Running-speed and endurance handlers registered')
return {Tick=tick,Restore=restore}
