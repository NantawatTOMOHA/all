-- Project RPG 1.00.61: dedicated MP raid reliability.
-- OnZombieDead attacker data is often missing in B42 (especially guns).
-- Audit the server-observed native kill count to roll for missed kills.
local Raid=require('RPG_Shared_HordeRaid')
-- 1.0.3 (author 1.20.08): only the multiplayer server awards raid kills, rolls raids or runs the spawn update.
local function mp()
    return type(isServer)=='function' and isServer()==true
end

local counters={}
local function username(player)
    if not player or not player.getUsername then return nil end
    local ok,n=pcall(function() return player:getUsername() end)
    if ok and type(n)=='string' and n~='' then return n end
    return nil
end
local function countKills(player)
    if not player or not player.getZombieKills then return nil end
    local ok,n=pcall(function()return player:getZombieKills() end)
    if not ok then return nil end
    n=tonumber(n)
    if not n or n~=n then return nil end
    return math.max(0,math.floor(n))
end
local function track(player)
    local name=username(player)
    if not name then return nil end
    local counter=counters[name]
    if not counter then
        -- Establish a baseline, NEVER retroactively trigger an old character's kills.
        counter={last=countKills(player),credited=0}
        counters[name]=counter
    end
    return counter
end
local function getAttacker(zombie)
    if not zombie then return nil end
    for _,method in ipairs({'getAttackedBy','getLastHitBy'}) do
        if zombie[method] then
            local ok,attacker=pcall(function()return zombie[method](zombie) end)
            if ok and attacker and (not instanceof or instanceof(attacker,'IsoPlayer')) then
                return attacker
            end
        end
    end
    return nil
end
local function onZombieDead(zombie)
    if not mp() or not zombie then return end
    local killer=getAttacker(zombie)
    if not killer then return end -- native server kill counter can still recover it
    if not require('PRPGE_KillGuard').First(zombie, 'raid') then return end   -- Survivor PDA 1.0.3: one roll per real death
    if zombie.getModData then
        local ok,md=pcall(function()return zombie:getModData() end)
        if ok and md then
            if md.RPGHordeRaidKillCount61==true then return end
            md.RPGHordeRaidKillCount61=true
        end
    end
    local counter=track(killer)
    if counter then counter.credited=counter.credited+1 end
    Raid.onKill(killer)
end
local function reconcile(player)
    local n=countKills(player)
    if not n then return end
    local counter=track(player)
    if not counter then return end
    if not counter.last or n<counter.last then
        counter.last=n;counter.credited=0
        return
    end
    local delta=n-counter.last
    local credited=counter.credited
    counter.last=n
    counter.credited=0
    local missing=math.max(0,delta-credited)
    if missing>0 then
        -- Avoid unbounded loops after admin/stat mods modify native kill stats.
        -- Survivor PDA 1.0.3: only deaths the server saw near the player (a mod raising the counter pays nothing more)
        local capped=require('PRPGE_KillGuard').Seen(player,math.min(missing,500),'raid')
        print(string.format('[Project RPG Horde] MP recovered %d/%d unattributed kill(s) for %s',
            capped,missing,tostring(username(player))))
        Raid.onKills(player,capped)
    end
end

-- B42 raid AI is simulated by whichever client currently owns each zombie.
-- ModData on newly registered zeds can arrive after ownership transfer. Send a
-- tiny, temporary identity snapshot to *nearby* clients so they can match only
-- the server-tagged, registered, still-active raid zombies by OnlineID.
-- This NEVER spawns/retargets a zombie on the server, changes network ownership,
-- or updates its ModData. Cap scanning and bandwidth for large raids.
local MP_TRACK_CMD='HordeRaidTrackerSync'
local scanCursor=0
local syncWarned=false
local function syncLocalRaidAI()
    if not sendServerCommand then return end
    local st=Raid.worldState and Raid.worldState() or nil
    local now=Raid.worldTime and Raid.worldTime() or 0
    if not st or st.active~=true or not st.owner or now>=(tonumber(st.endsAt) or 0) then return end
    local players=getOnlinePlayers and getOnlinePlayers() or nil
    local cell=getCell and getCell() or nil
    local zs=cell and cell.getZombieList and cell:getZombieList() or nil
    if not players or not zs or not zs.size then return end
    local ownerPlayer=nil
    for i=0,players:size()-1 do
        local p=players:get(i)
        if p and username(p)==st.owner then ownerPlayer=p;break end
    end
    if not ownerPlayer then return end
    local count=zs:size()
    if count<1 then scanCursor=0;return end
    local entries={}
    local inspected=math.min(count,1500)
    for _=1,inspected do
        if scanCursor>=count then scanCursor=0 end
        local z=zs:get(scanCursor)
        scanCursor=scanCursor+1
        if z and z.getOnlineID and z.getModData and not (z.isDead and z:isDead()) then
            local md=z:getModData()
            local expires=md and tonumber(md.RPGHordeRaidEndsAt76) or nil
            if md and md.RPGHordeRaid_v28==true
                and md.RPGHordeRaidOwner==st.owner and expires and expires>now
                and math.abs(expires-(tonumber(st.endsAt) or 0))<0.001 then
                local ok,id=pcall(function()return z:getOnlineID()end)
                id=ok and tonumber(id) or nil
                if id and id>=0 then
                    local dx=z:getX()-ownerPlayer:getX()
                    local dy=z:getY()-ownerPlayer:getY()
                    if dx*dx+dy*dy<=140*140 then
                        entries[#entries+1]={id=id,x=z:getX(),y=z:getY()}
                        if #entries>=160 then break end
                    end
                end
            end
        end
    end
    if #entries==0 then return end
    local payload={owner=st.owner,endsAt=tonumber(st.endsAt),entries=entries}
    -- Other players standing beside a raid zombie may become its local AI
    -- authority; never send the target identity to clients elsewhere on map.
    for i=0,players:size()-1 do
        local p=players:get(i)
        if p and not (p.isDead and p:isDead()) then
            local dx=p:getX()-ownerPlayer:getX()
            local dy=p:getY()-ownerPlayer:getY()
            if dx*dx+dy*dy<=160*160 then
                sendServerCommand(p,'RPGSkillTree',MP_TRACK_CMD,payload)
            end
        end
    end
end
local function onMinute()
    if not mp() then return end
    -- Server-owned players only. Client-provided kill claims are never trusted.
    local players=getOnlinePlayers and getOnlinePlayers() or nil
    if players then
        for i=0,players:size()-1 do
            local player=players:get(i)
            if player then
                local ok,err=pcall(reconcile,player)
                if not ok then print('[Project RPG Horde] MP kill audit error: '..tostring(err)) end
            end
        end
    end
    local ok,err=pcall(Raid.update)
    if not ok then print('[Project RPG Horde] MP update error: '..tostring(err)) end
    local syncOK,syncErr=pcall(syncLocalRaidAI)
    if not syncOK and not syncWarned then
        syncWarned=true
        print('[Project RPG Horde] MP tracker snapshot error: '..tostring(syncErr))
    end
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(onZombieDead) end
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(onMinute) end
print('[Project RPG Horde] 1.00.61 MP raid kill audit / spawn recovery installed')
return true
