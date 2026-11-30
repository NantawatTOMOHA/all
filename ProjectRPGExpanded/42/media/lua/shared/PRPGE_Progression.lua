-- Shared SP/MP progression, v0.10.25. Level L costs this amount to reach L+1.
-- 150 credited kills/hour is a design reference, never a clock-based reward.
local P={VERSION=25,MAX_LEVEL=999,BASE_KILL_XP=15,REFERENCE_KILLS_PER_HOUR=150}
P.DEFAULT_KILL_XP=16   -- v0.10.100: a kill gives 16 XP (the curve keeps its 15-XP reference)
function P.KillsForNext(level)
 local n=math.max(1,math.min(998,math.floor(tonumber(level) or 1)))
 if n<=22 then return math.floor(10+15*(n-1)+.75*(n-1)*(n-2)+.5) end
 return 640+(n-22)
end
-- v0.10.87: session length: Long (the intended game) x1, Balanced x0.33, Fast x0.10 of the XP per level.
P.PACE={.90,.33,.10}   -- v0.10.100: Long (the standard pace) x0.90
function P.Pace()
 local ok,v=pcall(function() return require('PRPGE_Settings').Get('SessionPace') end)
 return P.PACE[ok and tonumber(v) or 1] or 1
end
function P.RequiredXP(level)
 if (tonumber(level) or 1)>=P.MAX_LEVEL then return 0 end
 return math.max(1,math.floor(P.KillsForNext(level)*P.BASE_KILL_XP*P.Pace()+.5))
end
function P.CumulativeXP(level)
 local total=0
 for current=1,math.min(P.MAX_LEVEL,math.max(1,math.floor(tonumber(level) or 1)))-1 do total=total+P.RequiredXP(current) end
 return total
end
function P.Apply(target)
 if target._PRPGE_PROGRESSION_25 then return end
 -- Preserve old requirements only for percentage-based save migration.
 if not P.LegacyRequirements then
  P.LegacyRequirements={}
  for level=1,998 do P.LegacyRequirements[level]=target.GetRequiredXP(level) end
 end
 local tableXP={[1]=0}
 for level=1,998 do tableXP[level+1]=P.RequiredXP(level) end
 target.LevelXPTable=tableXP;target.MAX_LEVEL=P.MAX_LEVEL
 target.FIXED_XP_AFTER_100=nil;target.GetRequiredXP=P.RequiredXP
 target._PRPGE_PROGRESSION_25=true
end
function P.ZombieXP()
 local value=tonumber(require('PRPGE_Settings').Get('KillXP'))
 if not value or value~=value or value==math.huge or value==-math.huge then return P.DEFAULT_KILL_XP end
 return math.max(0,math.min(1000000,math.floor(value)))
end
return P
