-- v0.10.49: in the user's B42.21 game the Lua built-ins `next` and `math.random`
-- are nil at runtime ("Object tried to call nil" in Supplies.Roll, Prestige and
-- node reset undoGenes). Restore them from what always exists: `pairs` returns
-- the `next` iterator, and the engine's ZombRand/ZombRandFloat replace random.
-- Loaded before every other file (alphabetical order) and re-checked on the
-- main game events in case something removes them later.
local function random(a,b)
 if a==nil then
  if ZombRandFloat then return ZombRandFloat(0,1) end
  return (ZombRand and ZombRand(1000000) or 0)/1000000
 end
 a=math.floor(a)
 if b==nil then if a<1 then return 1 end;return ZombRand(a)+1 end
 b=math.floor(b);if b<a then return a end
 return ZombRand(a,b+1)
end
local function ensure()
 if type(next)~='function' and type(pairs)=='function' then
  local ok,f=pcall(pairs,{})
  if ok and type(f)=='function' then next=f end
 end
 if type(math)=='table' and type(math.random)~='function' and ZombRand then math.random=random end
end
ensure()
PRPGE_EnsureBuiltins=ensure
-- v0.10.51: position i wrapped into 1..n. Kahlua's % keeps the sign of the dividend
-- (Java remainder), so "(i-1+dir)%n+1" returned 0 when stepping left from 1.
function PRPGE_Wrap(i,n)
 n=math.floor(tonumber(n) or 0);if n<1 then return 1 end
 i=math.floor(tonumber(i) or 1)-1
 return i-math.floor(i/n)*n+1
end
if Events then
 for _,name in ipairs({'OnGameBoot','OnGameStart','OnServerStarted','OnCreatePlayer','OnLoad','EveryOneMinute'}) do
  if Events[name] and Events[name].Add then Events[name].Add(ensure) end
 end
end
