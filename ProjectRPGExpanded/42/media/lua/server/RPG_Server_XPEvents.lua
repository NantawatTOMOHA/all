-------------------------------------------------
-- RPG_Server_XPEvents.lua - B42.21 SP/MP hotfix
-- SP: player zombie kill counter (avoids unreliable last-attacker values)
-- MP: server-authoritative OnZombieDead as before
-------------------------------------------------
local ServerCommands = require "RPG_Server_Commands"
local Calculate = require "RPG_Server_Calculate"
local State = require "RPG_Server_State"
local KillGuard = require "PRPGE_KillGuard"   -- Survivor PDA 1.0.3
-- SandboxVars are world-owned. Read on award, rather than at script-load,
-- so loading an existing save and an updated sandbox remains safe.
local DEFAULT_XP_PER_KILL = 100
local MAX_XP_PER_KILL = 1000000

local function getBaseXPPerKill()
    local group = SandboxVars and SandboxVars.RPGSkillTree
    local raw = group and group.KillXP
    local amount = tonumber(raw)
    if not amount or amount ~= amount or amount == math.huge or amount == -math.huge then
        return DEFAULT_XP_PER_KILL
    end
    return math.max(0, math.min(MAX_XP_PER_KILL, math.floor(amount)))
end

local function isSP()
    return isMultiplayer ~= nil and not isMultiplayer()
end

local function getLevel(player)
    local st = State.Ensure(player)
    return st and (tonumber(st.level) or 1) or 1
end

-- Lucky XP rolls once per credited kill. Announce *each new reward event* once:
-- no 30-second cooldown, and no repeated announcements for the same event.
-- When an MP kill-counter reconciliation includes multiple procs, the player
-- receives one informative notification with the total number of procs.
local LUCKY_SAY = "Massive XP gained. It's a lucky day."

local function reportLucky(player, procCount, totalKills, silentCatchup)
    if procCount <= 0 then return end
    local username = 'unknown'
    if player and player.getUsername then
        local ok, name = pcall(function() return player:getUsername() end)
        if ok and name then username = tostring(name) end
    end
    print(string.format('[RPG XP][Lucky] player=%s procs=%d kills=%d source=%s (1%% per eligible kill)',
        username, procCount, totalKills, silentCatchup and 'MP-catchup' or 'direct/SP'))

    if not player then return end
    local message = LUCKY_SAY
    -- SP message can be translated at the time of award (MP is client-localized).
    if isSP() and type(getText) == 'function' then
        local ok, localized = pcall(getText, 'UI_RPG_LuckyXP_Proc')
        if ok and type(localized) == 'string' and localized ~= ''
            and localized ~= 'UI_RPG_LuckyXP_Proc' then
            message = localized
        end
    end
    if procCount > 1 then message = message .. ' (x' .. tostring(procCount) .. ')' end
    if isSP() then
        -- In SP, the awarding process owns the player and shows one balloon.
        if player.Say then player:Say(message) end
    else
        if type(sendServerCommand) ~= 'function' then
            print('[RPG XP][Lucky] WARNING: server notification API unavailable')
            return
        end
        -- Persistently increasing server-issued notification ID: the client
        -- drops *only duplicate packets*, never a second genuine Lucky proc.
        local st = State.Ensure(player)
        if not st then return end
        local nextId = math.max(0, math.floor(tonumber(st.rpgLuckyNoticeSeq43) or 0)) + 1
        st.rpgLuckyNoticeSeq43 = nextId
        sendServerCommand(player, 'RPGSkillTree', 'LuckyXPProc', {
            procs = procCount, noticeId = nextId
        })
    end
end

local function rewardKills(player, count, zombie, silentCatchup, bonus, share)   -- 1.0.3: bonus = kills of extra XP (bandits); 1.0.6: share of the XP (a companion dog's kill)
    if not player or count <= 0 then return end
    KillGuard.CountReal(player, count)   -- 1.0.3: real kills (trader kill jobs)
    count = KillGuard.Allow(player, count)   -- 1.0.3: rate ceiling for kill rewards
    if count <= 0 then return end
    bonus = math.min(math.max(0, math.floor(tonumber(bonus) or 0)), count)   -- 1.0.3: a bandit's extra XP (PRPGE_NPCs)
    require('PRPGE_Supplies').Award(player,count)
    local baseXP = getBaseXPPerKill()
    if baseXP <= 0 then return end
    local oldLevel = getLevel(player)
    local total = 0
    local luckyCount = 0
    for i = 1, count + bonus do   -- 1.0.3: a bandit pays double
        local xp, triggered = baseXP, false
        if Calculate and Calculate.CalculateXP then
            xp, triggered = Calculate.CalculateXP(player, baseXP,
                { type = "ZombieKill", zombie = zombie })
        end
        xp = tonumber(xp) or 0
        if share then xp = xp * math.max(0, math.min(1, tonumber(share) or 1)) end   -- Survivor PDA 1.0.6
        if xp > 0 then
            total = total + xp
            if triggered == true then luckyCount = luckyCount + 1 end
        end
    end
    if total <= 0 then return end
    ServerCommands.GiveXP(player, total)
    reportLucky(player, luckyCount, count, silentCatchup)
    local newLevel = getLevel(player)
    if newLevel > oldLevel then
        -- Client announces only an accepted authoritative PushState so the
        -- displayed level and notification can never disagree.
        print(string.format("[RPG XP] Level increased %d -> %d", oldLevel, newLevel))
    end
end

-- MP only: do not double-pay SP kills, which are counted below.
local function getKillerPlayer(zombie)
    if not zombie then return nil end
    local attacker = nil
    if zombie.getAttackedBy then attacker = zombie:getAttackedBy() end
    if not attacker and zombie.getLastHitBy then attacker = zombie:getLastHitBy() end
    if attacker and instanceof(attacker, "IsoPlayer") then return attacker end
    return nil
end

-- B42 MP can omit the IsoPlayer attacker on some deaths (especially with
-- modded gun damage). Use the *server-observed* native zombie kill counter to
-- reconcile those kills without trusting client-supplied kill packets.
local function readKillCount(player)
    if not player or not player.getZombieKills then return nil end
    local ok, value=pcall(function() return player:getZombieKills() end)
    if not ok then return nil end
    value=tonumber(value)
    if not value then return nil end
    return math.max(0, math.floor(value))
end

local function reconcileMP(player)
    local kills=readKillCount(player)
    if kills==nil then return end
    local st=State.Ensure(player)
    if not st then return end

    -- v36 sometimes intentionally rewound this counter to spread >100 missed
    -- kills over several minutes. Never replay that unfinished backlog when
    -- upgrading; establish an exact new baseline instead.
    if st.rpgMPAccountingVersion ~= 37 then
        st.rpgMPAccountingVersion=37
        st.rpgMPLastKills=kills
        st.rpgMPEventCredits=0
        return
    end

    local last=tonumber(st.rpgMPLastKills)
    if last==nil or kills<last then
        st.rpgMPLastKills=kills
        st.rpgMPEventCredits=0
        return
    end

    local delta=kills-last
    local direct=math.max(0,tonumber(st.rpgMPEventCredits) or 0)
    -- Survivor PDA 1.0.5: credited kills the counter did not show yet (it can lag behind the death event) wait up to
    -- 10 s for it instead of being dropped, so an uncredited kill of a teammate is never paid to this player
    local now=getTimestampMs and tonumber(getTimestampMs()) or 0
    local carry=math.max(0,tonumber(st.prpgeCreditCarry) or 0);local carryAt=tonumber(st.prpgeCreditAt) or 0
    if not (carry>0 and now>=carryAt and now-carryAt<=10000) then carry=0 end
    local fresh=direct;direct=direct+carry
    -- Account for native counter and attributed OnZombieDead events in one
    -- observation window. Never preserve stale event credits indefinitely:
    -- a kill not counted by the game must not suppress later missed kills.
    st.rpgMPLastKills=kills
    st.rpgMPEventCredits=0
    local extra=math.max(0,delta-direct)
    local left=math.min(1000,math.max(0,direct-delta))   -- 1.0.5: still waiting for the counter
    st.prpgeCreditCarry=left;st.prpgeCreditAt=(left>0 and carry>0) and carryAt or now
    KillGuard.Direct(player,fresh)   -- Survivor PDA 1.0.4: the credited kills come off the game's reports (1.0.5: each once)
    if extra>0 then
        -- Single award for the entire observed delta, rather than delayed
        -- 100-kill chunks which announced more levels every game minute.
        -- In normal play delta is small. Guard absurd native-stat jumps.
        -- 1.0.3: only zombie deaths the server saw near the player and nobody was credited with: a mod that
        -- raises the kill counter (a pellet or a hit counted as a kill) pays nothing more
        local amount,bandits=KillGuard.Claim(player,math.min(extra,5000))
        if amount>0 then rewardKills(player,amount,nil,true,bandits) end
        KillGuard.Summary(player,delta,direct,extra,amount)   -- 1.0.4: one line every 10 minutes
        if extra>amount then
            print('[RPG XP][MP] kill counter rose '..tostring(extra-amount)..' more than the deaths seen near the player: not paid')
        end
    end
end

local function onZombieDead(zombie)
    if isSP() or not (type(isServer) == 'function' and isServer()) then return end   -- 1.0.3: server only
    local player = getKillerPlayer(zombie)
    if not player then return end -- Missing attribution is covered by MP polling.
    -- A zombie death event must grant XP at most once on the server.
    if zombie and zombie.getModData then
        local ok,md=pcall(function() return zombie:getModData() end)
        if ok and md then
            if md.RPGMPKillXP37 == true then return end
            md.RPGMPKillXP37=true
        end
    end
    if not KillGuard.Attributed(zombie) then return end   -- 1.0.3: the same zombie dying again pays nothing
    local st=State.Ensure(player)
    if st then
        local current=readKillCount(player)
        if st.rpgMPAccountingVersion ~= 37 then
            st.rpgMPAccountingVersion=37
            -- Avoid historic v36 catch-up, while preserving credit for this
            -- event whether the native stat updates before or afterward.
            st.rpgMPLastKills=math.max(0,(current or 0)-1)
            st.rpgMPEventCredits=0
        elseif st.rpgMPLastKills==nil then
            st.rpgMPLastKills=math.max(0,(current or 0)-1)
            st.rpgMPEventCredits=0
        end
        st.rpgMPEventCredits=math.min(10000,(tonumber(st.rpgMPEventCredits) or 0)+1)
    end
    rewardKills(player,1,zombie,nil,KillGuard.XPFactor(zombie)-1)   -- 1.0.3: a bandit pays double, other NPCs nothing
end
Events.OnZombieDead.Add(onZombieDead)
-- Survivor PDA 1.0.12: single player with Bandits - a bandit the player killed never shows on the kill counter (Bandits
-- takes it back off): paid here from the death, double XP like every hostile NPC
local function onBanditDeadSP(zombie)
    if not isSP() or not KillGuard.TakeBandit then return end
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    if not player then return end
    if KillGuard.TakeBandit(player,zombie)>0 then rewardKills(player,1,zombie,nil,1) end
end
Events.OnZombieDead.Add(onBanditDeadSP)
-- Survivor PDA 1.0.6: kill rewards for other modules (server/PRPGE_CompanionDogs.lua): (player, kills, zombie, share, bonus)
PRPGE_RewardKills=function(player,count,zombie,share,bonus) return rewardKills(player,count,zombie,nil,bonus,share) end

local function onMPMinute()
    if isSP() or not (type(isServer) == 'function' and isServer()) or not getOnlinePlayers then return end   -- 1.0.3: server only
    local players=getOnlinePlayers()
    if not players then return end
    for i=0,players:size()-1 do
        local player=players:get(i)
        if player then reconcileMP(player) end
    end
end
if Events.EveryOneMinute then Events.EveryOneMinute.Add(onMPMinute) end
-- Survivor PDA 1.0.5: also every 2 real seconds - an in-game minute can last a real minute on servers with long days,
-- and the games' death reports wait only 30 s; uncredited kills now pay right after the kill, not in a later lump
local lastCheck=0
if Events.OnTick then require('PRPGE_Tick').Add(function()
    local t=getTimestampMs and tonumber(getTimestampMs()) or 0
    if t>=lastCheck and t-lastCheck<2000 then return end
    lastCheck=t
    onMPMinute()
end) end

-- B42.21 SP fix #3: OnTick is a client in-game event. Its previous
-- server-file registration did not run in SP (console(4) had zero XP
-- heartbeat messages). Client periodically invokes this SP-only handler.
-- Never trust a claimed kill count from the client: read player stats here.
ServerCommands.SPKillCounterUpdate = function(player)
    if not isSP() then return false end
    if not player then return false end

    local ok, raw = pcall(function() return player:getZombieKills() end)
    if not ok then
        print('[RPG XP][SP] ERROR getZombieKills: ' .. tostring(raw))
        return false
    end
    local kills = tonumber(raw)
    if not kills then return false end
    kills = math.max(0, math.floor(kills))

    local st = State.Ensure(player)
    if not st then return false end
    local last = tonumber(st.rpgSPRewardedKills)
    if not last then
        -- Existing saves: do not retroactively award older kills.
        st.rpgSPRewardedKills = kills
        print(string.format('[RPG XP][SP] baseline established at %d kills', kills))
        return true
    end
    if kills < last then
        st.rpgSPRewardedKills = kills
        print(string.format('[RPG XP][SP] counter reset from %d to %d', last, kills))
        return true
    end
    local delta = kills - last
    if delta <= 0 then return true end

    -- Cap batches defensively; the next client notification can claim
    -- additional kills, without losing any from the saved counter.
    local awardCount = math.min(delta, 100)
    st.rpgSPRewardedKills = last + awardCount
    -- 1.0.3: only deaths seen near the player (a mod raising the kill counter pays nothing more)
    local seen, bandits = KillGuard.Claim(player, awardCount)
    if seen > 0 then rewardKills(player, seen, nil, nil, bandits) end
    print(string.format('[RPG XP][SP] %d kill(s) counted, %d seen and rewarded; counter %d -> %d; totalXP=%s',
        awardCount, seen, last, st.rpgSPRewardedKills, tostring(st.totalXP)))
    return true
end

print('[RPG XP][SP/MP] XP handlers loaded (SP client polling / MP zombie death)')
return true
