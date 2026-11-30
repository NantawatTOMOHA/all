-- B42 multiplayer: zombie movement classification is server-owned.
-- Never call doSprinter()/doFastShambler() from a non-authoritative
-- client OnZombieUpdate: it can race the network owner and corrupt motion.
local Danger=require('RPG_Shared_WorldDanger')
local function multiplayer() return type(isMultiplayer)=='function' and isMultiplayer() end
-- Zombies that appear together (a cell loading) share one stage reading for up to a second.
local function onZombie(zombie)
    if multiplayer() then return end
    Danger.applyZombie(zombie,true,Danger.RecentContext())
end
-- Survivor PDA 1.0.3: no OnZombieUpdate. The game called it for every zombie every frame (30,000 calls a second
-- with 500 zombies) to re-check each one every 0.5 s. One pass per tick now walks the cell's zombie list instead:
-- every zombie is still checked every 0.5 s, the stage is read once a second, nothing runs while world danger is
-- off, and nothing at all on a multiplayer client (the server owns zombie speed there).
local CYCLE=2000   -- Survivor PDA 1.0.7: every zombie every 2 s (was 0.5 s)
local cursor,last,carry,mp=0,nil,0,nil
local warned=false
local function onTick()
    if mp==nil then mp=multiplayer() and true or false end
    if mp then return end
    local now=getTimestampMs and tonumber(getTimestampMs()) or nil
    if not now then return end
    if not last or now<last then last=now;return end
    local dt=math.min(CYCLE,now-last);last=now
    if dt<=0 then return end
    local cell=getCell and getCell() or nil
    local zs=cell and cell:getZombieList() or nil
    if not zs then return end
    local size=zs:size()
    if size<=0 then cursor,carry=0,0;return end
    carry=carry+size*dt/CYCLE
    local n=math.floor(carry)
    if n<1 then return end
    carry=carry-n
    if n>size then n,carry=size,0 end
    local ctx=Danger.RecentContext()   -- read again at most once a second
    if ctx.stage<=0 then carry=0;return end
    for _=1,n do
        if cursor>=size then cursor=0 end
        local z=zs:get(cursor)
        cursor=cursor+1
        if z then
            local ok,err=pcall(Danger.applyZombie,z,true,ctx)
            if not ok and not warned then warned=true;print('[Survivor PDA] world danger check failed: '..tostring(err)) end
        end
    end
end
if Events and Events.OnZombieCreate then Events.OnZombieCreate.Add(onZombie) end
if Events and Events.OnTick then require('PRPGE_Tick').Add(onTick,1,'WorldDangerClient') end
return true
