-- Multiplayer/server world danger: HP and speed classification are server-owned.
local Danger=require('RPG_Shared_WorldDanger')
local lastStage=nil
local cursor=0
local function isHost()
    return type(isServer)=='function' and isServer()
end
local function onZombie(zombie)
    if isHost() then Danger.applyZombie(zombie,true,Danger.RecentContext()) end   -- Survivor PDA 1.0.3
end
local function onMinute()
    if not isHost() or not Danger.enabled() then return end
    local stage=Danger.stage()
    if stage~=lastStage then
        print(string.format('[Project RPG Danger] world age %.1f days, danger stage %d/5, zombie HP x%.2f, raid x%.2f',
            Danger.worldHours()/24,stage,Danger.stats(stage).health,Danger.stats(stage).raid))
        lastStage=stage
    end
    -- Server OnZombieUpdate is not guaranteed in Build 42. Process newly loaded
    -- zombies from the cell list with a per-minute budget, not every server tick.
    local cell=getCell and getCell() or nil
    local zombies=cell and cell.getZombieList and cell:getZombieList() or nil
    if not zombies or not zombies.size then return end
    local size=zombies:size()
    if size<=0 then cursor=0;return end
    if cursor>=size then cursor=0 end
    local budget=math.min(300,size)
    local ctx=Danger.Context()   -- Survivor PDA 1.0.3: the stage read once per pass, not per zombie
    for i=1,budget do
        local z=zombies:get(cursor)
        cursor=(cursor+1)%size
        if z then
            local ok,err=pcall(Danger.applyZombie,z,true,ctx)
            if not ok and not Danger._serverWarning then
                Danger._serverWarning=true
                print('[Project RPG Danger] zombie update failed: '..tostring(err))
            end
        end
    end
end
if Events then
    if Events.OnZombieCreate then Events.OnZombieCreate.Add(onZombie) end
    if Events.EveryOneMinute then Events.EveryOneMinute.Add(onMinute) end
end
return true
