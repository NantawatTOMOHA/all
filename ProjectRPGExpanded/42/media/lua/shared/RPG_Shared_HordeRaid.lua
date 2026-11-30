-- RPG Skill Tree v28 - timed horde raid, B42.21
-- Server-authoritative in MP, client-side only in SP. World-wide persistent cooldown.
local Raid = {}
local Danger = require('RPG_Shared_WorldDanger')
-- Dedicated servers do not necessarily report their multiplayer state using
-- the same Lua global as connected game clients.
local function isMP()
    if type(isServer)=='function' and isServer() then return true end
    return type(isMultiplayer)=='function' and isMultiplayer()
end
-- 1.0.3 (author 1.20.08): the shared raid code is also loaded by MP clients (HUD); only the server, or SP, rolls,
-- spawns and steers raids.
local function raidAuthority()
    return not isMP() or (type(isServer)=='function' and isServer()==true)
end
Raid.CHANCE_PER_KILL = 0.002
Raid.TOTAL_ZOMBIES = 300
Raid.DURATION_HOURS = 2
Raid.COOLDOWN_HOURS = 24 -- starts after the three-hour spawning window
Raid.MIN_RADIUS = 45
Raid.MAX_RADIUS = 78

-- Read world/server sandbox options at the moment the raid is rolled.
-- Defaults preserve v28 behavior for pre-existing saves without these options.
local function configValue(option, fallback, minimum, maximum)
    local group = SandboxVars and SandboxVars.RPGSkillTree or nil
    local configured=require('PRPGE_Settings').Get(option)
    local value = tonumber(configured~=nil and configured or (group and group[option]))
    if not value or value ~= value then value = fallback end
    return math.max(minimum, math.min(maximum, value))
end

function Raid.chancePercent()
    -- v0.10.92: x the danger difficulty (Normal x1)
    return math.min(100, configValue('HordeRaidChancePercent', 0.10, 0, 100)*Danger.difficulty().chance)
end
function Raid.totalZombies()
    local base=math.floor(configValue('HordeRaidSize', 300, 1, 5000))
    -- A raid freezes its world danger multiplier at the start.
    return math.max(1,math.min(50000,math.floor(base*Danger.raidMultiplier()+0.5)))
end
-- v0.10.100: the wait after a horde gets shorter at every higher danger stage (stage 1 the full value).
Raid.STAGE_COOLDOWN = {1, 0.85, 0.70, 0.60, 0.50}
function Raid.stageCooldown()
    local ok,stage=pcall(Danger.stage)
    stage=ok and tonumber(stage) or 0
    return Raid.STAGE_COOLDOWN[math.max(1,math.min(5,math.floor(stage)))] or 1
end
function Raid.cooldownHours()
    return math.floor(configValue('HordeRaidCooldownHours', 18, 0, 720)*Danger.difficulty().cooldown*Raid.stageCooldown()+0.5)   -- v0.10.92, v0.10.100
end
function Raid.durationHours()
    return configValue('HordeRaidDurationHours', Raid.DURATION_HOURS, 0.5, 72)
end
local SAVE_KEY = 'RPGSkillTree_HordeRaid_v28'
local TWO_PI = math.pi * 2

local function hours()
    if not getGameTime then return nil end
    local gt = getGameTime()
    return gt and gt.getWorldAgeHours and tonumber(gt:getWorldAgeHours()) or nil
end

local function save()
    return (ModData and ModData.getOrCreate) and ModData.getOrCreate(SAVE_KEY) or nil
end

local function username(player)
    if not player then return nil end
    if not isMP() then return '__SP__' end
    if player.getUsername then
        local n = player:getUsername()
        if type(n)=='string' and n~='' then return n end
    end
    return nil
end

local function isAlive(player)
    return player and not (player.isDead and player:isDead())
end

local function targetPlayer(owner)
    if not owner then return nil end
    if owner=='__SP__' then return getPlayer and getPlayer() or nil end
    local players = getOnlinePlayers and getOnlinePlayers() or nil
    if not players then return nil end
    for i=0, players:size()-1 do
        local player=players:get(i)
        if username(player)==owner then return player end
    end
    return nil
end

local function notify(player, phase)
    if not isAlive(player) then return end
    if isMP() then
        if sendServerCommand then
            sendServerCommand(player,'RPGSkillTree','HordeRaidAlert',{phase=phase})
        end
    else
        local key = phase=='start' and 'UI_RPG_HordeRaid_Start' or 'UI_RPG_HordeRaid_End'
        if player.Say and getText then player:Say(getText(key)) end
    end
end

local function expireIfFinished(st, now)
    if st.active ~= true then return false end
    local endHour=tonumber(st.endsAt) or 0
    if now < endHour then return false end
    st.active=false
    -- The cooldown was frozen when this raid started, and is saved with the world.
    st.nextEligibleAt=math.max(tonumber(st.nextEligibleAt) or 0, endHour)
    local owner=st.owner
    st.owner=nil
    notify(targetPlayer(owner),'end')
    return true
end

local function safeSquare(x,y,z)
    local cell=getCell and getCell() or nil
    local sq=cell and cell.getGridSquare and cell:getGridSquare(x,y,z) or nil
    if not sq then return false end
    if sq.isOutside and not sq:isOutside() then return false end
    if sq.getBuilding and sq:getBuilding() then return false end
    if sq.getRoom and sq:getRoom() then return false end
    if sq.isSolidFloor and not sq:isSolidFloor() then return false end
    if sq.haveFire and sq:haveFire() then return false end
    -- Survivor PDA 1.0.8: never on a farm plot
    if sq.getObjects then
        local ok,farm=pcall(function()
            local list=sq:getObjects()
            for i=0,list:size()-1 do
                local o=list:get(i);local s=o and o:getSprite();local n=s and s:getName()
                if n and (n:find('vegetation_farming',1,true) or n:find('vegetation_gardening',1,true)) then return true end
            end
            return false
        end)
        if ok and farm then return false end
    end
    return true
end

-- Survivor PDA 1.0.12 (report: raids spawned inside the safehouse, in the house of the base): never in a safehouse,
-- near the target's safehouse, in a walled yard, inside the base the target is in, or (single player) in sight
Raid.SH_MARGIN=12
local function shRects(player)
    local out={}
    if not SafeHouse then return out end
    local function add(sh) if sh and sh.getX then local ok,r=pcall(function() return {sh:getX(),sh:getY(),sh:getW(),sh:getH()} end);if ok and r then out[#out+1]=r end end end
    pcall(function() add(SafeHouse.getSafeHouse(player:getCurrentSquare())) end)
    pcall(function() add(SafeHouse.hasSafehouse(player)) end)
    return out
end
function Raid.Clear(player,x,y,z,ctx)
    local okP,P=pcall(require,'PRPGE_DangerPopulation');if not okP or type(P)~='table' then return true end
    local sq=getCell():getGridSquare(x,y,z);if not sq then return false end
    if P.Safehouse(sq) then return false end
    local m=Raid.SH_MARGIN
    for _,r in ipairs(ctx.sh) do if x>=r[1]-m and x<r[1]+r[3]+m and y>=r[2]-m and y<r[2]+r[4]+m then return false end end
    if P.Seen(sq) or P.Enclosed(x,y,z) then return false end
    if ctx.inBase and not P.WallBetween(ctx.px,ctx.py,x,y) then return false end
    return true
end
-- Never teleport enemies into rooms, directly onto a player, or unloaded map squares.
local function findSpot(player)
    local px,py=player:getX(),player:getY()
    local z=0  -- outdoors at ground level even if survivor is upstairs
    -- Dedicated servers can stream much less terrain than a local client.
    -- Progressively look for *loaded* outdoor squares nearer to the player,
    -- without ever placing a zombie inside a room or on the survivor.
    local mp=isMP()
    local ctx={sh=shRects(player),px=math.floor(px),py=math.floor(py)}   -- 1.0.12
    do local okP,P=pcall(require,'PRPGE_DangerPopulation');if okP and type(P)=='table' then local ok,v=pcall(P.Enclosed,ctx.px,ctx.py,0,P.BASE);ctx.inBase=ok and v end end
    for attempt=1,(mp and 90 or 30) do
        local angle=(ZombRand(1000000) / 1000000) * TWO_PI
        local r
        if mp then
            -- Survivor PDA 1.0.8: farther first (players: raids spawned on top of them and their gardens)
            if attempt<=30 then r=40+ZombRand(16)
            elseif attempt<=60 then r=28+ZombRand(12)
            else r=18+ZombRand(10) end
        else
            r=(attempt<=18) and (60+ZombRand(19)) or (Raid.MIN_RADIUS+ZombRand(18))
        end
        local x=math.floor(px+math.cos(angle)*r)
        local y=math.floor(py+math.sin(angle)*r)
        if safeSquare(x,y,z) and Raid.Clear(player,x,y,z,ctx) then return x,y,z end   -- 1.0.12
    end
    return nil
end

-- B42 multiplayer zombie network identity can initially be -1.  Touching
-- target/movement or transmitting ModData before the ID exists produces
-- invalid zombie packets.  Queue these zombies until the engine registers them.
local pendingRaidZombies = {}
-- Throttle repeat target orders without changing the original target selection.
local lastAimMs=setmetatable({}, {__mode='k'})
local AIM_INTERVAL_MS=5000
local function realMillis()
    if type(getTimestampMs)=='function' then
        local ok,v=pcall(getTimestampMs)
        if ok and tonumber(v) then return tonumber(v) end
    end
    if type(getTimeInMillis)=='function' then
        local ok,v=pcall(getTimeInMillis)
        if ok and tonumber(v) then return tonumber(v) end
    end
    if os and type(os.time)=='function' then return os.time()*1000 end
    return (hours() or 0)*3600000
end
local function onlineReady(zombie)
    if not isMP() then return true end
    if not zombie or not zombie.getOnlineID then return false end
    local ok,id=pcall(function() return zombie:getOnlineID() end)
    return ok and tonumber(id) and tonumber(id)>=0
end

local function tagRaidZombie(zombie,owner,endsAt)
    if require('PRPGE_NPCs').IsNPC(zombie) then return false end   -- 1.0.3: never an NPC
    if not zombie or not zombie.getModData then return end
    local md=zombie:getModData()
    if not md then return end
    md.RPGHordeRaid_v28 = true
    md.RPGHordeRaidOwner = owner
    md.RPGHordeRaidEndsAt76 = tonumber(endsAt) or 0
end

local function aimAtOwner(zombie,player)
    if require('PRPGE_NPCs').IsNPC(zombie) then return false end   -- 1.0.3: never an NPC
    if not onlineReady(zombie) or not isAlive(player) then return false end
    local current=nil
    if zombie.getTarget then
        local ok,target=pcall(function() return zombie:getTarget() end)
        if ok then current=target end
    end
    -- Set the target only when AI has selected someone else; continuously
    -- changing movement directives destabilizes client ownership/prediction.
    if current~=player then
        local ms=realMillis()
        local prev=lastAimMs[zombie]
        if not prev or ms<prev or ms-prev>=AIM_INTERVAL_MS then
            if zombie.setTarget then zombie:setTarget(player) end
            if zombie.setTargetSeenTime then zombie:setTargetSeenTime(3600) end
            if zombie.spotted then zombie:spotted(player,true) end
            if zombie.pathToCharacter then zombie:pathToCharacter(player) end
            lastAimMs[zombie]=ms
        end
    end
    return true
end

local function registerRaidZombie(zombie,owner,endsAt)
    if require('PRPGE_NPCs').IsNPC(zombie) then return false end   -- 1.0.3: never an NPC
    tagRaidZombie(zombie,owner,endsAt)
    if not onlineReady(zombie) then
        -- Do not retain unloaded or never-registered zombies forever.
        pendingRaidZombies[zombie]={owner=owner,endsAt=endsAt,queuedAt=hours() or 0}
        return
    end
    if isMP() and zombie.transmitModData then
        pcall(function() zombie:transmitModData() end)
    end
    local world=save()
    local now=hours() or 0
    if not isMP() or (world and world.active==true and world.owner==owner
       and now<(tonumber(world.endsAt) or 0) and now<(tonumber(endsAt) or 0)) then
        aimAtOwner(zombie,targetPlayer(owner))
    end
end

local function processPendingZombies()
    if not isMP() then return end
    local processed=0
    for zombie,info in pairs(pendingRaidZombies) do
        if processed>=150 then break end
        processed=processed+1
        local now=hours() or 0
        local world=save()
        if not zombie or (zombie.isDead and zombie:isDead())
            or now >= (tonumber(info.endsAt) or 0)
            or now-(tonumber(info.queuedAt) or now)>0.5
            or not world or world.active~=true or world.owner~=info.owner
            or now >= (tonumber(world.endsAt) or 0) then
            pendingRaidZombies[zombie]=nil
        elseif onlineReady(zombie) then
            -- Only share authoritative raid identity after network registration.
            if zombie.transmitModData then
                local ok,err=pcall(function() zombie:transmitModData() end)
                if not ok and not Raid._dataWarned then
                    Raid._dataWarned=true
                    print('[Project RPG Horde] ModData sync: '..tostring(err))
                end
            end
            aimAtOwner(zombie,targetPlayer(info.owner))
            pendingRaidZombies[zombie]=nil
        end
    end
end

-- Refresh only current raid zombies that have a stable owner and network ID.
-- Never adopt ownerless zombies into another raid, nor force old raid zombies
-- to hunt their previous victim forever during subsequent cooldowns.
local function repathRaidZombies(st,now)
    if not isMP() then return end
    local cell=getCell and getCell() or nil
    local zombies=cell and cell.getZombieList and cell:getZombieList() or nil
    if not zombies then return end
    local cache={}
    local active=st.active==true and now<(tonumber(st.endsAt) or 0)
    for i=0,zombies:size()-1 do
        local zombie=zombies:get(i)
        if zombie and zombie.getModData and not (zombie.isDead and zombie:isDead()) and onlineReady(zombie) then
            local md=zombie:getModData()
            if md and md.RPGHordeRaid_v28 then
                -- The zombie belongs to THIS raid only. Old or ownerless zombies
                -- never inherit the next raid's owner after a cooldown.
                local owner=md.RPGHordeRaidOwner
                local expiresAt=tonumber(md.RPGHordeRaidEndsAt76)
                local stillActive=active and expiresAt and expiresAt>0
                    and now<expiresAt and st.owner==owner
                    and math.abs(expiresAt-(tonumber(st.endsAt) or 0))<0.001
                -- Clear only the forced target after a raid has expired; vanilla
                -- AI is free to acquire an ordinary target later.
                if not stillActive and not md.RPGHordeRaidTargetCleared76 then
                    lastAimMs[zombie]=nil
                    md.RPGHordeRaidTargetCleared76=true
                    if zombie.getTarget and zombie.setTarget then
                        local ok,tgt=pcall(function()return zombie:getTarget()end)
                        if ok and tgt and tgt.getUsername then
                            local nameOK,name=pcall(function()return tgt:getUsername()end)
                            if nameOK and name==owner then
                                pcall(function()zombie:setTarget(nil)end)
                                if zombie.setTargetSeenTime then
                                    pcall(function()zombie:setTargetSeenTime(0)end)
                                end
                            end
                        end
                    end
                end
                if stillActive and type(owner)=='string' and owner~='' then
                    if cache[owner]==nil then cache[owner]=targetPlayer(owner) or false end
                    local player=cache[owner]
                    if player and isAlive(player) then
                        local dx=zombie:getX()-player:getX()
                        local dy=zombie:getY()-player:getY()
                        if dx*dx+dy*dy<=125*125 then
                            local ok,err=pcall(aimAtOwner,zombie,player)
                            if not ok and not Raid._repathWarned then
                                Raid._repathWarned=true
                                print('[Project RPG Horde] Repath failed: '..tostring(err))
                            end
                        end
                    end
                end
            end
        end
    end
end

-- Explicit vanilla outfits are necessary for correct persistent corpse gear.
-- nil used to create 'Dressed in No Outfit' zombies on B42 multiplayer.
local RAID_OUTFITS={'Generic01','Generic02','Young','Biker'}
local function spawnBatch(player,amount,endsAt)
    if type(addZombiesInOutfit)~='function' or not isAlive(player) then
        Raid._spawnFailure='missing spawn API or target offline'
        return 0
    end
    local count=0
    local failure=nil
    local owner=username(player)
    for i=1,amount do
        local x,y,z=findSpot(player)
        if not x then
            failure='no loaded outdoor spawn square'
            break
        end
        local outfit=RAID_OUTFITS[1+ZombRand(#RAID_OUTFITS)]
        local ok,spawned=pcall(addZombiesInOutfit,x,y,z,1,outfit,50)
        if not ok then
            failure='addZombiesInOutfit failed: '..tostring(spawned)
        elseif not spawned then
            failure='addZombiesInOutfit returned nil'
        end
        if ok and spawned then
            local n=spawned.size and spawned:size() or 0
            if n==0 then failure='spawn returned an empty list' end
            for j=0,n-1 do
                local zombie=spawned:get(j)
                -- World Danger server processing will apply movement/HP after
                -- network registration instead of mutating half-created zeds.
                if not isMP() then Danger.applyZombie(zombie,true) end
                local targetOK,err=pcall(registerRaidZombie,zombie,owner,endsAt)
                if not targetOK then print('[RPG Horde] Tagging failed: '..tostring(err)) end
                count=count+1
            end
        end
    end
    Raid._spawnFailure=(count==0 and failure) or nil
    return count
end

function Raid.onKill(player)
    if not raidAuthority() then return false end
    if not require('PRPGE_Settings').Get('HordesEnabled') then return false end
    if not isAlive(player) then return false end
    local now=hours()
    local st=save()
    if not now or not st then return false end
    expireIfFinished(st,now)
    if st.active==true or now < (tonumber(st.nextEligibleAt) or 0) then return false end
    if not username(player) then return false end
    local percent = Raid.chancePercent()
    if percent <= 0 then return false end
    -- Integer roll, supports fractional percentages down to 0.0001%.
    local roll=ZombRand(1000000)
    st.eligibleKillRolls=math.max(0,tonumber(st.eligibleKillRolls) or 0)+1
    if roll >= percent * 10000 then return false end
    print(string.format('[Project RPG Horde] Raid triggered by %s after %d eligible roll(s); chance %.4f%%',
        tostring(username(player)),st.eligibleKillRolls,percent))
    st.active=true
    st.owner=username(player)
    st.startsAt=now
    st.durationHours=Raid.durationHours()  -- Freeze per raid, like size and cooldown.
    st.endsAt=now+st.durationHours
    st.nextEligibleAt=st.endsAt+Raid.cooldownHours()
    st.targetCount=Raid.totalZombies()
    st.spawned=0
    st.eligibleKillRolls=0
    notify(player,'start')
    -- First distant wave immediately, then spread remaining spawns across the selected duration.
    Raid.update()
    return true
end

function Raid.onKills(player,n)
    if not raidAuthority() then return false end
    for i=1,math.min(math.max(0,tonumber(n) or 0),500) do
        if Raid.onKill(player) then return true end
    end
    return false
end

function Raid.update()
    if not raidAuthority() then return 0 end
    local now=hours()
    local st=save()
    if not now or not st then return 0 end
    if not require('PRPGE_Settings').Get('HordesEnabled') then
        if st.active then st.active=false;notify(targetPlayer(st.owner),'end') end
        return 0
    end
    processPendingZombies()
    repathRaidZombies(st,now)
    if st.active~=true then return 0 end
    if expireIfFinished(st,now) then return 0 end
    local player=targetPlayer(st.owner)
    if not isAlive(player) then
        -- Owner logged out / died: stay persistent until the configured end.
        return 0
    end
    local elapsed=math.max(0,now-(tonumber(st.startsAt) or now))
    local total = math.max(1,math.min(50000,math.floor(tonumber(st.targetCount) or Raid.TOTAL_ZOMBIES)))
    local firstWave = math.min(10,total)
    -- Existing v28/v29 raids have no durationHours. Recover their actual
    -- saved start/end window instead of altering a raid already in progress.
    local savedDuration=tonumber(st.durationHours)
    local storedWindow=(tonumber(st.endsAt) or 0)-(tonumber(st.startsAt) or 0)
    local duration=(savedDuration and savedDuration>0 and savedDuration)
        or (storedWindow>0 and storedWindow) or Raid.DURATION_HOURS
    -- Scale the rate to the configured horde size and duration.
    local desired=math.min(total,firstWave+math.floor(elapsed*(total-firstWave)/duration))
    local done=math.max(0,tonumber(st.spawned) or 0)
    local perMinuteCap=math.max(10,math.ceil(total/(duration*60)))
    local toSpawn=math.min(perMinuteCap,math.max(0,desired-done))
    if toSpawn<=0 then return 0 end
    local added=spawnBatch(player,toSpawn,st.endsAt)
    st.spawned=math.min(total,done+added)
    if added==0 then
        -- No silent endless 0/zombie progress: explain inability to spawn.
        if now-(tonumber(Raid._lastSpawnWarningAt) or -999)>0.25 then
            Raid._lastSpawnWarningAt=now
            print('[Project RPG Horde] Raid ACTIVE but zero zombies spawned: '
                ..tostring(Raid._spawnFailure or 'unknown')..' (owner='..tostring(st.owner)..')')
        end
    end
    return added
end

-- Pure helpers to support regression tests without altering game logic.
Raid.worldState=save
Raid.worldTime=hours
return Raid
