local P=require 'PRPGE_Progression'
P.Apply(require 'RPG_Server_LevelTable')
local State=require 'RPG_Server_State'
if not State._PRPGE_PROGRESSION_25 then
 local default=State.Default
 State.Default=function(...)
  local state=default(...);state.prpgeProgressionVersion=P.VERSION
  state.xpNext=P.RequiredXP(state.level)
  return state
 end
 local ensure=State.Ensure
 State.Ensure=function(player)
  local state=ensure(player)
  if state and (tonumber(state.prpgeProgressionVersion) or 0)<P.VERSION then
   -- Existing characters keep earned levels, SP, purchases and lifetime accounting.
   -- Preserve fractional progress, not old raw XP which could grant a level windfall.
   local oldNeed=(P.LegacyRequirements or {})[state.level] or 0
   local fraction=oldNeed>0 and math.max(0,math.min(.999999999,(tonumber(state.xp) or 0)/oldNeed)) or 0
   local need=P.RequiredXP(state.level)
   state.xp=need>0 and math.min(need-1,math.floor(need*fraction)) or 0
   state.prpgeProgressionVersion=P.VERSION
  end
  if state then state.xpNext=P.RequiredXP(state.level) end
  return state
 end
 State._PRPGE_PROGRESSION_25=true
end
local Calc=require 'RPG_Server_Calculate'
if not Calc._PRPGE_KILL_XP_25 then
 local calculate=Calc.CalculateXP
 Calc.CalculateXP=function(player,baseXP,context)
  -- Retain the original equipment/lucky-XP calculator and kill-attribution path.
  -- Memory Stones and other non-kill XP grants do not pass through this override.
  -- Survivor PDA 1.0.12 (user): the kill's base by the kind of zombie and the world's danger stage (shared/PRPGE_KillXP.lua)
  if type(context)=='table' and context.type=='ZombieKill' then
   local okK,KX=pcall(require,'PRPGE_KillXP')
   if okK and type(KX)=='table' and KX.ForKill then baseXP=KX.ForKill(player,context.zombie) else baseXP=P.ZombieXP() end
  end
  return calculate(player,baseXP,context)
 end
 Calc._PRPGE_KILL_XP_25=true
end
return P
