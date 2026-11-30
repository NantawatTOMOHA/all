-- Project RPG 1.00.67: world-age-driven threat scaling.
-- Stage 1 at world creation; +1 stage per configured 30 in-game days, max 5.
-- The server owns zombie health; client syncs movement class for visible zombies.
local Danger = {}
-- v0.10.60 (Project RPG Expanded): a gentler start, a steady climb, a hard but survivable
-- stage 5. Stage 1: mostly shamblers, weaker zombies, half-size raids.
local DEFAULTS = {
    {slow=80,fast=20,sprint=0,hp=90,raid=0.5},
    {slow=60,fast=40,sprint=0,hp=100,raid=1},
    {slow=40,fast=57,sprint=3,hp=115,raid=1.25},
    {slow=25,fast=68,sprint=7,hp=130,raid=1.5},
    {slow=15,fast=73,sprint=12,hp=150,raid=2},
}
-- The defaults before v0.10.60: a world that still has one of them gets the new value.
local OLD_DEFAULTS = {
    {slow=30,fast=70,sprint=0,hp=100,raid=1},
    {slow=20,fast=80,sprint=0,hp=110,raid=2},
    {slow=10,fast=89,sprint=1,hp=120,raid=3},
    {slow=0,fast=95,sprint=5,hp=130,raid=4},
    {slow=0,fast=90,sprint=10,hp=150,raid=5},
}
local function option(key,fallback,minimum,maximum,old)
    local tab=SandboxVars and SandboxVars.RPGSkillTree or nil
    local configured=require('PRPGE_Settings').Get(key)
    local n=tonumber(configured~=nil and configured or (tab and tab[key]))
    if configured==nil and n~=nil and old~=nil then
        for _,o in ipairs(type(old)=='table' and old or {old}) do if math.abs(n-o)<1e-6 then n=fallback end end
    end
    if not n or n~=n then n=fallback end
    return math.max(minimum,math.min(maximum,n))
end
function Danger.enabled()
    local tab=SandboxVars and SandboxVars.RPGSkillTree or nil
    local v=require('PRPGE_Settings').Get('WorldDangerEnabled')
    if v==nil then return true end
    return not (v==false or v==0 or v=='false')
end
function Danger.worldHours()
    local gt=getGameTime and getGameTime() or nil
    return (gt and gt.getWorldAgeHours and tonumber(gt:getWorldAgeHours())) or 0
end
-- v0.10.92 (Project RPG Expanded): danger difficulty on top of every stage value (setting WorldDangerDifficulty,
-- 2 = Normal = the values as set). hp / raid scale zombie health and horde size, chance / cooldown how often a
-- horde comes, days how long a stage lasts; toFast moves that share of shamblers to fast shamblers and toSprint
-- that share of fast shamblers to sprinters (negative: the other way).
Danger.DIFFICULTY={
    {hp=0.8,raid=0.6,chance=0.6,cooldown=1.5,days=1.5,toFast=-0.25,toSprint=-0.5},
    {hp=1,raid=1,chance=1,cooldown=1,days=1,toFast=0,toSprint=0},
    {hp=1.2,raid=1.3,chance=1.3,cooldown=0.8,days=0.8,toFast=0.15,toSprint=0.1},
    {hp=1.4,raid=1.7,chance=1.7,cooldown=0.65,days=0.65,toFast=0.3,toSprint=0.2},
    {hp=1.75,raid=2.2,chance=2.2,cooldown=0.5,days=0.5,toFast=0.45,toSprint=0.35},
    -- v0.10.93: Custom - the detailed values exactly as set, no multiplier.
    {hp=1,raid=1,chance=1,cooldown=1,days=1,toFast=0,toSprint=0},
}
Danger.DIFFICULTY_NAMES={'DangerEasy','DangerNormal','DangerHard','DangerVeryHard','DangerInsane','DangerCustom'}
Danger.CUSTOM=6
function Danger.difficulty()
    local ok,v=pcall(function() return require('PRPGE_Settings').Get('WorldDangerDifficulty') end)
    local n=math.floor(tonumber(ok and v or nil) or 2)
    if n<1 or n>Danger.CUSTOM then n=2 end
    return Danger.DIFFICULTY[n],n
end
-- v0.10.93: only the Custom difficulty reads the detailed values (days per stage and every stage's options).
function Danger.custom()
    local _,n=Danger.difficulty()
    return n==Danger.CUSTOM
end
function Danger.applyDifficulty(s)
    local d=Danger.difficulty()
    if d.toSprint<0 then local m=s.sprint*-d.toSprint;s.sprint=s.sprint-m;s.fast=s.fast+m end
    if d.toFast<0 then local m=s.fast*-d.toFast;s.fast=s.fast-m;s.slow=s.slow+m end
    if d.toFast>0 then local m=s.slow*d.toFast;s.slow=s.slow-m;s.fast=s.fast+m end
    if d.toSprint>0 then local m=s.fast*d.toSprint;s.fast=s.fast-m;s.sprint=s.sprint+m end
    s.health=math.max(0.1,math.min(10,s.health*d.hp))
    s.raid=math.max(0.1,math.min(10,s.raid*d.raid))
    return s
end
-- Survivor PDA 1.0.0: the session length sets the pace of the danger too: the days per stage count for Long;
-- Balanced halves them, Fast takes a sixth (30 -> 15 -> 5 at the default).
Danger.PACE={1,0.5,1/6}
function Danger.paceFactor()
    local ok,v=pcall(function() return require('PRPGE_Settings').Get('SessionPace') end)
    local n=math.floor(tonumber(ok and v or nil) or 1)
    return Danger.PACE[n] or 1
end
function Danger.baseDaysPerStage()
    local d=Danger.difficulty()
    if Danger.custom() then return math.floor(option('WorldDangerDaysPerStage',30,1,365)) end
    return math.max(1,math.floor(30*d.days+0.5))
end
function Danger.daysPerStage()
    return math.max(1,math.floor(Danger.baseDaysPerStage()*Danger.paceFactor()+0.5))
end
function Danger.stage()
    if not Danger.enabled() then return 0 end
    local worldDays=math.max(0,Danger.worldHours()/24)
    return math.min(5,1+math.floor(worldDays/Danger.daysPerStage()))
end
function Danger.stats(stage)
    local n=math.max(1,math.min(5,math.floor(tonumber(stage) or 1)))
    local preset=DEFAULTS[n]
    if not Danger.custom() then
        return Danger.applyDifficulty({slow=preset.slow,fast=preset.fast,sprint=preset.sprint,health=preset.hp/100,raid=preset.raid})
    end
    local prefix='WorldDangerS'..n
    local slow=option(prefix..'Slow',preset.slow,0,100,OLD_DEFAULTS[n].slow)
    local fast=option(prefix..'Fast',preset.fast,0,100,OLD_DEFAULTS[n].fast)
    local sprint=option(prefix..'Sprint',preset.sprint,0,100,OLD_DEFAULTS[n].sprint)
    local sum=slow+fast+sprint
    if sum<=0 then slow,fast,sprint,sum=preset.slow,preset.fast,preset.sprint,100 end
    local out={
        slow=slow/sum*100, fast=fast/sum*100, sprint=sprint/sum*100,
        health=option(prefix..'HealthPercent',preset.hp,10,1000,OLD_DEFAULTS[n].hp)/100,
        -- v0.10.71: the raid sizes of v0.10.60-v0.10.70 count as old defaults too.
        raid=option(prefix..'RaidMultiplier',preset.raid,0.1,10,{OLD_DEFAULTS[n].raid,({0.5,1,1.5,2,2.5})[n]}),
    }
    return Danger.applyDifficulty(out)
end
-- Survivor PDA 1.0.3: the stage and its numbers change only every few in-game days, but every zombie check read about
-- six settings and the world clock. Danger.Context() reads them once for a pass over many zombies; zombies that
-- appear together share one reading for up to a second (Danger.RecentContext).
-- Survivor PDA 1.0.6: "Danger controls zombie speed" off: zombies keep the world's own speed.
function Danger.speedOn()
    local ok,v=pcall(function() return require('PRPGE_Settings').Get('DangerZombieSpeed') end)
    return not (ok and v==false)
end
function Danger.Context()
    local stage=Danger.stage()
    return {stage=stage,stats=stage>0 and Danger.stats(stage) or nil,speed=Danger.speedOn()}
end
local recent,recentAt=nil,nil
function Danger.RecentContext()
    local now=getTimestampMs and tonumber(getTimestampMs()) or nil
    if not recent or not now or not recentAt or now<recentAt or now-recentAt>1000 then recent=Danger.Context();recentAt=now end
    return recent
end
-- 1.0.3: plain functions for pcall (no new closure for every zombie)
local function zOnlineID(z) return z:getOnlineID() end
local function zCrawling(z) return z:isCrawling() end
local function zSpeedType(z) return z:getSpeedType() end
local function zWalkType(z) return z:getWalkType() end
local function zModData(z) return z:getModData() end
local function zHealth(z) return z:getHealth() end
local function zSetHealth(z,h) z:setHealth(h) end
local function zSpeed(z,desired)
    if desired==1 then z:doSprinter() elseif desired==2 then z:doFastShambler() else z:doShambler() end
end
function Danger.raidMultiplier()
    local stage=Danger.stage()
    if stage<=0 then return 1 end
    return Danger.stats(stage).raid
end
-- Roll is based on zombie network ID if available. Position is fallback for
-- zombies not assigned a network ID yet. No per-frame random re-rolls.
local function zombieRoll(zombie)
    local id=nil
    if zombie.getOnlineID then
        local ok,number=pcall(zOnlineID,zombie)
        if ok then id=tonumber(number) end
    end
    if id and id>=0 then return (id*7193+1277)%10000/100 end
    local x=(zombie.getX and tonumber(zombie:getX())) or 0
    local y=(zombie.getY and tonumber(zombie:getY())) or 0
    return ((math.floor(x)*191+math.floor(y)*307+157)%10000)/100
end
function Danger.chooseSpeed(stats,roll)
    if roll<stats.slow then return 3 end -- vanilla: Shambler
    if roll<stats.slow+stats.fast then return 2 end -- Fast Shambler
    return 1 -- Sprinter
end
-- Use the vanilla IsoZombie movement-category methods.  Writing to the Java
-- speedType field via Lua causes Kahlua errors in Build 42.21 and does not
-- initialize the matching walk animation/speed modifiers.
local function applySpeed(zombie,desired)
    if desired~=1 and desired~=2 and desired~=3 then return false end
    -- Keep vanilla crawler movement intact. Apply the assigned category once
    -- the zombie stands up, rather than forcing a crawler to run on its feet.
    if zombie.isCrawling then
        local ok,crawling=pcall(zCrawling,zombie)
        if ok and crawling then return false end
    end
    local ok,current=pcall(zSpeedType,zombie)
    if ok and tonumber(current)==desired then
        -- B42 can reset the walk variant while leaving speedType unchanged.
        local walkOK,walkType=pcall(zWalkType,zombie)
        if not walkOK or type(walkType)~='string' then return true end
        local prefix=string.lower(walkType)
        local category=prefix:find('^sprint') and 1 or (prefix:find('^slow') and 3 or 2)
        if category==desired then return true end
    end
    local worked,err=pcall(zSpeed,zombie,desired)
    if not worked then
        if not Danger._speedWarning then
            Danger._speedWarning=true
            print('[Project RPG Danger] vanilla zombie speed method failed: '..tostring(err))
        end
        return false
    end
    return true
end
function Danger.applyZombie(zombie,authority,ctx)   -- 1.0.3: ctx = Danger.Context() shared by a pass
    local stage=ctx and ctx.stage or Danger.stage()
    local speedOn=ctx and ctx.speed;if speedOn==nil then speedOn=Danger.speedOn() end   -- Survivor PDA 1.0.6
    if stage<=0 or not zombie or (zombie.isDead and zombie:isDead()) then return false end
    if not zombie.getModData then return false end
    -- Bandits NPC uses IsoZombie; leave its movement and HP under Bandits control.
    -- No Bandits dependency: normal zombies have no Bandit flag.
    if zombie.getVariableBoolean and zombie:getVariableBoolean("Bandit") then return false end
    if require('PRPGE_NPCs').IsNPC(zombie) then return false end   -- Survivor PDA 1.0.3: NPC mods (1.0.6: every one, Stay With Me too)
    -- MP server may observe freshly created zombies before they have a valid
    -- network ID. Avoid sending speed/animation changes at ID=-1.
    if authority and type(isServer)=='function' and isServer() and zombie.getOnlineID then
        local idOK,id=pcall(zOnlineID,zombie)
        if not idOK or not tonumber(id) or tonumber(id)<0 then return false end
    end
    local ok,md=pcall(zModData,zombie)
    if not ok or not md then return false end
    -- Preserve saved classifications from 1.00.67/68: no additional HP scaling.
    if md.RPGWorldDangerStage67~=nil then
        if speedOn then applySpeed(zombie,tonumber(md.RPGWorldDangerSpeed67)) end
        return false
    end
    local stats=ctx and ctx.stats or Danger.stats(stage)
    local speed=Danger.chooseSpeed(stats,zombieRoll(zombie))
    if not authority then
        -- In MP, the server alone writes persistent zombie classification and
        -- health. Clients may apply the same deterministic vanilla movement
        -- type for the locally simulated zombie without tagging its ModData.
        -- This prevents a client-side OnZombieCreate event from marking a
        -- zombie "processed" before the server has multiplied its health.
        if speedOn then applySpeed(zombie,speed) end
        return false
    end
    md.RPGWorldDangerStage67=stage
    md.RPGWorldDangerSpeed67=speed
    if authority and zombie.getHealth and zombie.setHealth then
        local healthOK,health=pcall(zHealth,zombie)
        health=tonumber(health)
        if healthOK and health and health>0 then
            local good,err=pcall(zSetHealth,zombie,health*stats.health)
            if not good and not Danger._healthWarning then
                Danger._healthWarning=true
                print('[Project RPG Danger] health adjust error: '..tostring(err))
            end
        end
    end
    if speedOn then applySpeed(zombie,speed) end
    return true
end
return Danger
