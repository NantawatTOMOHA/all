--[[
    Stay With Me: Sim Life - following and fighting.
    - Fight style (Options > Mods): Helper (you do the work) / Normal / Hunter.
    - Any fight or job order ends "home" mode, so she actually goes.
    - No kill stealing: the zombie you're fighting is yours.
    - Kill count ("How many kills?"), rarer "Mine!" style lines.
    - Lines fit what just happened (no "quiet day" right after zombies).
    - She steps out of your way when you walk at her.
    - Her torch shines as a narrow beam in front of her, not a glow round her.
    - She remembers places: home, "this petrol station again", "I remember this shop".
    Works for he / she / they: no gendered words in any line.
]]
SWMFight = SWMFight or {}
local F = SWMFight
local function log(m) print("[SWMFight] " .. tostring(m)) end
local function C() return SWMChill or {} end
local function body() if Bridge and Bridge.alive and Bridge.alive() then return Bridge.body end end
local function now() return (Bridge and Bridge.time) or 0 end
local function secs(s) return math.floor(s * 60) end
local function say(t) local c = C() if c.say then c.say(t) else pcall(function() Bridge.say(t) end) end end
local function chat(t) if not SWMChatty or SWMChatty() then say(t) end end   -- chit-chat only (Chatty option)
local function rnd(a, b) return a + ZombRand(b - a + 1) end
local function pickL(l) return l[1 + ZombRand(#l)] end
local function dist2(x1, y1, x2, y2) local dx, dy = x1 - x2, y1 - y2 return dx * dx + dy * dy end
local function joined() return not (SWMLife and SWMLife.met) or SWMLife.met() end

-- ---------------------------------------------------------------- fight style option
-- 1 Helper: she only fights what comes at you or her, never runs off to chase kills
-- 2 Normal: her mod's own settings
-- 3 Hunter: she goes after anything she can see
F.style = 2
local styleOpt = nil
pcall(function()
    if not (PZAPI and PZAPI.ModOptions) then return end
    local opt = PZAPI.ModOptions:create("StayWithMeFight", "Stay With Me - How they fight")
    if opt.addComboBox then
        styleOpt = opt:addComboBox("style", "Fight style",
            "Helper: you do the work, they back you up. Normal: as their mod does it. Hunter: they go after everything.")
        styleOpt:addItem("Helper (you do the work)", false)
        styleOpt:addItem("Normal", true)
        styleOpt:addItem("Hunter", false)
    end
    if opt.addTickBox then
        F.chatOpt = opt:addTickBox("chatty", "Chatty", true,
            "Ticked: they chat about your skills, kills and what you're doing. Untick for a quiet companion who only says what matters.")
    end
end)
-- "Chatty" option: false = no chit-chat (skills, kills, reactions, fun lines). Orders and warnings still talk.
function SWMChatty()
    local v = true
    if F.chatOpt and F.chatOpt.getValue then pcall(function() v = F.chatOpt:getValue() end) end
    return v ~= false
end
local function currentStyle()
    if F.boost then return 3 end   -- "Go get them": Hunter until everything near you is dead
    local v = nil
    if styleOpt and styleOpt.getValue then pcall(function() v = styleOpt:getValue() end) end
    return tonumber(v) or 2
end

local ORIG = nil
local function applyStyle(style)
    if not (BridgeData and BridgeData.COMBAT) then return end
    if not ORIG then
        ORIG = {}
        for k, m in pairs(BridgeData.COMBAT) do
            ORIG[k] = {}
            for a, b in pairs(m) do ORIG[k][a] = b end
        end
    end
    for k, o in pairs(ORIG) do
        local m = BridgeData.COMBAT[k]
        for a, b in pairs(o) do m[a] = b end
        if not m.passive then
            -- "Go get them" (aggressive) always clears hard, whatever fight style is picked
            local st = (k == "aggressive") and 3 or style
            if st == 1 then
                -- Helper: your safety first. Only what's right on you or on her; you get the kills.
                m.engageSelf = math.min(o.engageSelf, 1.6)
                m.engageRed = math.min(o.engageRed, 1.8)
                m.targetMax = math.min(o.targetMax, 3.0)
                m.approach = math.min(o.approach, 2.0)
                m.leash = math.min(o.leash, 3.0)
                m.rank = "player"
            elseif st == 3 then
                m.engageSelf = math.max(o.engageSelf, 5)
                m.engageRed = math.max(o.engageRed * 1.6, 8)
                m.targetMax = math.max(o.targetMax * 1.6, 10)
                m.approach = math.max(o.approach * 1.6, 8)
                m.leash = math.max(o.leash * 1.6, 8)
            end
            -- and it clears around YOU (nearest to you first), not just round herself
            if k == "aggressive" then m.rank = "player" end
        end
    end
    F.style = style
    log("fight style " .. ({ "Helper", "Normal", "Hunter" })[style])
end
local styleTick = 0
Events.OnTick.Add(function()
    styleTick = styleTick + 1
    if (styleTick + 397) % 120 ~= 0 then return end
    local s = currentStyle()
    if s ~= F.style or not ORIG then applyStyle(s) end
end)
-- Helper: never sprint after a kill
local runTick = 0
Events.OnTick.Add(function()
    if F.style ~= 1 then return end
    local cm = nil pcall(function() cm = BridgeData.combatOf(Bridge.store) end)
    if cm == "aggressive" then return end            -- "Go get them": run in, no holding back
    if BridgeFight and BridgeFight.target and BridgeMove and BridgeMove.walkType == "Run" then
        local b, t = body(), BridgeFight.target
        if b and t then
            local d = 99 pcall(function() d = math.sqrt(dist2(b:getX(), b:getY(), t:getX(), t:getY())) end)
            if d > 1.5 then BridgeMove.walkType = "Walk" end
        end
    end
end)

-- ---------------------------------------------------------------- orders end "home" mode
local function endHome()
    local c = C()
    if c.on and c.stop then c.stop(true) end
    if c.alarm then c.alarm = nil end
    pcall(function() local c = C() c.patrol = nil end)
    pcall(function() if Bridge.mode ~= "follow" then Bridge.setMode("follow") end end)
end
local function hookOrders()
    if not BridgeMenu or BridgeMenu.SWMFightHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMFightHooked = true
    local base = BridgeMenu.onCombat
    if base then
        BridgeMenu.onCombat = function(mode, ...)
            if mode ~= "stayback" and mode ~= "aggressive" then endHome() end   -- Go get them at home: clear it, stay home
            local r = base(mode, ...)
            if mode == "aggressive" then
                -- go straight away: pick a target on the very next step, no waiting
                pcall(function() local c = C() if c.forceStand and c.sittingNow and body() and c.sittingNow(body()) then c.forceStand() end end)
                -- out and about: stick with you. At home: she sweeps the house instead (no running back to you)
                if not C().on then pcall(function() if Bridge.mode ~= "follow" then Bridge.setMode("follow") end end) end
                pcall(function()
                    BridgeFight.guardOnly = false
                    BridgeFight.lastPick = -1e9
                    if BridgeFight.state ~= "swing" then BridgeFight.target, BridgeFight.state = nil, "idle" end
                end)
            end
            return r
        end
    end
    for _, name in ipairs({ "onJobLootArea", "onJobChopTree", "onJobCleanUp", "onJobClearPlants", "onLootThis" }) do
        local b2 = BridgeMenu[name]
        if b2 then
            BridgeMenu[name] = function(...)
                local c = C()
                if c.on and c.stop then c.stop(true) end
                return b2(...)
            end
        end
    end
    return true
end
if not hookOrders() then Events.OnGameStart.Add(hookOrders) end

-- ---------------------------------------------------------------- "Go get them": a burst, not a setting
-- Picking Go get them makes them clear hard around you straight away (whatever fight style you set),
-- then go back to how they were once nothing's left near you.
local function zombiesNear(p, r)
    local n = 0
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and z ~= body() and z:isAlive() and z:getHealth() > 0 and math.abs(z:getZ() - p:getZ()) < 0.8
                and not (BridgeData and BridgeData.harmless and BridgeData.harmless(z))
                and dist2(z:getX(), z:getY(), p:getX(), p:getY()) < r * r then n = n + 1 end
        end
    end)
    return n
end
local function startBoost()
    local st = Bridge.store
    local prev = st and st.combat or nil
    if prev == "aggressive" or prev == nil then prev = (BridgeData and BridgeData.DEFAULT_COMBAT) or "bodyguard" end
    local c0 = C()
    local atHome = false pcall(function() atHome = c0.home ~= nil and c0.atHome ~= nil and c0.atHome() == true end)
    F.boost = { prev = prev, clearSince = nil, home = c0.on == true or atHome }
    applyStyle(3)
    pcall(function() BridgeFight.guardOnly = false end)
    pcall(function() BridgeFight.lastPick = -1e9 end)   -- pick a target right now, not on the next check
    log("go get them: clearing around you")
end
local function endBoost(said)
    local B = F.boost if not B then return end
    F.boost = nil
    pcall(function() local c = C() c.patrol = nil end)
    pcall(function() Bridge.setCombat(B.prev) end)
    applyStyle(currentStyle())
    -- back to following you (not at home, and not if you told them to wait), and a word about it
    if not B.home and not B.noFollow then pcall(function() if Bridge.mode ~= "follow" then Bridge.setMode("follow") end end) end
    if said then
        local c = C()
        local l = { "All clear. That was close.", "That's the lot. Thanks for the backup.", "Done. You okay?",
                    "Phew. Too close.", "Clear. Thanks, I needed that." }
        pcall(function() if c.say then c.say(l[1 + ZombRand(#l)]) end end)
    end
    log("go get them: all clear, back to " .. tostring(B.prev))
end
local function hookBoost()
    if not BridgeMenu or not BridgeMenu.onCombat or BridgeMenu.SWMBoostHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMBoostHooked = true
    local base = BridgeMenu.onCombat
    BridgeMenu.onCombat = function(mode, ...)
        if mode == "aggressive" then
            if not F.boost then startBoost() end
        elseif F.boost then
            F.boost = nil   -- you picked another style yourself: that one sticks
            applyStyle(currentStyle())
        end
        return base(mode, ...)
    end
    return true
end
if not hookBoost() then Events.OnGameStart.Add(hookBoost) end
local boostTick = 0
Events.OnTick.Add(function()
    boostTick = boostTick + 1
    if (boostTick + 5) % 30 ~= 0 or not F.boost then return end
    local p = getPlayer() if not p or not body() then endBoost(false) return end
    pcall(function() BridgeFight.guardOnly = false end)
    -- at home: walk every room of the house once (killing anything there) before calling it clear
    local c = C()
    if F.boost.home then
        if not F.boost.rooms then
            F.boost.rooms, F.boost.ri = {}, 0
            pcall(function()
                local hx, hy, hz = c.cx or (c.home and c.home[1]), c.cy or (c.home and c.home[2]), c.cz or (c.home and c.home[3])
                local hsq = getCell():getGridSquare(hx, hy, hz)
                local defs = hsq:getBuilding():getDef():getRooms()
                local floors = {}
                for _, z in ipairs(c.homeFloors and c.homeFloors() or { hz }) do floors[z] = true end
                for i = 0, defs:size() - 1 do
                    local r = defs:get(i)
                    if floors[r:getZ()] then
                        table.insert(F.boost.rooms, { x = (r:getX() + r:getX2()) / 2, y = (r:getY() + r:getY2()) / 2, z = r:getZ() })
                    end
                end
            end)
            c.patrol = true
            pcall(function() if c.hush then c.hush() end end)   -- drop what she was doing, sounds and all
        end
        local b = body()
        local r = F.boost.rooms[F.boost.ri]
        local arrived = r and b and dist2(b:getX(), b:getY(), r.x, r.y) < 2.5 * 2.5 and math.abs(b:getZ() - r.z) < 0.5
        if (not r or arrived or getTimestampMs() > (F.boost.roomUntil or 0)) and zombiesNear(b or p, 8) == 0 then
            F.boost.ri = F.boost.ri + 1
            -- next: the closest room she hasn't checked yet (a clean walk round, no going back to the start)
            local R, ri = F.boost.rooms, F.boost.ri
            local fromX, fromY, fromZ = (b or p):getX(), (b or p):getY(), (b or p):getZ()
            local best, bd = nil, 1e18
            for k = ri, #R do
                local q = R[k]
                local d = dist2(fromX, fromY, q.x, q.y) + math.abs(q.z - fromZ) * 400
                if d < bd then best, bd = k, d end
            end
            if best then R[ri], R[best] = R[best], R[ri] end
            r = R[ri]
            if r then
                F.boost.roomUntil = getTimestampMs() + 15000
                pcall(function()
                    if Bridge.mode ~= "wait" then Bridge.setMode("wait") end   -- go to the room, don't trail after you
                    local st = Bridge.store
                    if st then st.waitX, st.waitY, st.waitZ = r.x, r.y, r.z end
                    Bridge.pose = nil
                    Bridge.target = { x = r.x, y = r.y, z = r.z }
                    Bridge.targetSince = Bridge.time
                end)
            end
        end
        if r then F.boost.clearSince = nil return end   -- still checking rooms
    end
    if zombiesNear(p, 15) > 0 then F.boost.clearSince = nil return end
    F.boost.clearSince = F.boost.clearSince or getTimestampMs()
    if getTimestampMs() - F.boost.clearSince > 4000 then endBoost(true) end
end)

-- in your car and driving off: she's not "at home" any more
local carTick = 0
Events.OnTick.Add(function()
    carTick = carTick + 1
    if (carTick + 410) % 60 ~= 0 then return end
    local c = C()
    if not c.on then return end
    local inside = false
    pcall(function() inside = BridgeCar and (BridgeCar.isInside() or BridgeCar.inCarForMenu()) end)
    if not inside then return end
    local p = getPlayer() if not p then return end
    if dist2(p:getX(), p:getY(), c.cx or 0, c.cy or 0) > ((c.RADIUS or 12) + 20) ^ 2 then
        pcall(function() if c.hush then c.hush() end end)
        c.stop(true)
        log("left home in the car: following you now")
    end
end)

-- ---------------------------------------------------------------- no kill stealing
F.yourTarget, F.yourHitAt = nil, -1e9
Events.OnWeaponHitCharacter.Add(function(attacker, target)
    local p = getPlayer()
    if attacker ~= p or not target then return end
    if not instanceof(target, "IsoZombie") then return end
    if target == body() then return end
    F.yourTarget, F.yourHitAt = target, now()
end)
local function yours(z)
    if F.boost then return false end   -- Go get them: they help with yours too
    if not z or z ~= F.yourTarget then return false end
    -- "Go get them": she jumps in on yours too
    local cm = nil pcall(function() cm = BridgeData.combatOf(Bridge.store) end)
    if cm == "aggressive" then return false end
    if now() - F.yourHitAt > secs(5) then return false end
    local p, b = getPlayer(), body()
    if not p or not b then return false end
    local alive = false pcall(function() alive = z:isAlive() and z:getHealth() > 0 end)
    if not alive then return false end
    -- it's on her: she defends herself
    if dist2(z:getX(), z:getY(), b:getX(), b:getY()) < 1.2 * 1.2 then return false end
    return dist2(z:getX(), z:getY(), p:getX(), p:getY()) < 3 * 3
end
local function hookThreat()
    if not (BridgeFight and BridgeFight.threat) or BridgeFight.SWMNoSteal then return BridgeFight ~= nil end
    BridgeFight.SWMNoSteal = true
    local base = BridgeFight.threat
    BridgeFight.threat = function(z, ...)
        if yours(z) then return math.huge end
        return base(z, ...)
    end
    return true
end
if not hookThreat() then Events.OnGameStart.Add(hookThreat) end
local stealTick = 0
Events.OnTick.Add(function()
    stealTick = stealTick + 1
    if (stealTick + 423) % 10 ~= 0 then return end
    if not (BridgeFight and BridgeFight.target) then return end
    if yours(BridgeFight.target) then
        BridgeFight.target = nil
        BridgeFight.state = "idle"
        local b = body()
        if b then pcall(function() BridgeMove.stopPath(b) end) end
    end
end)

-- ---------------------------------------------------------------- kill count
local KILLS = {
    { 0,   { "None yet. Give me a chance!", "Zero. I'm a lover, not a fighter." } },
    { 1,   { "Just the one. Still counts!", "One. Don't laugh." } },
    { 10,  { "%d. Not bad, right?", "%d so far. I'm getting the hang of this." } },
    { 50,  { "%d. I've stopped feeling bad about it.", "%d. Who's counting? ...Me. I am." } },
    { 200, { "%d. I'm basically a professional now.", "%d. Don't get on my bad side." } },
}
local function sayKills()
    local n = 0 pcall(function() n = BridgeKills.count() end)
    local set = KILLS[1][2]
    for _, k in ipairs(KILLS) do if n >= k[1] then set = k[2] end end
    local line = pickL(set)
    line = line:gsub("%%d", tostring(n))
    local you = nil pcall(function() you = getPlayer():getZombieKills() end)
    say(line)
    if you then
        if you > n then say("You've got " .. tostring(you) .. " though. Show-off.")
        elseif you < n then say("And you've got " .. tostring(you) .. ". Just saying.")
        else say("Same as you. " .. tostring(you) .. " each!") end
    end
end
F.sayKills = sayKills
Events.OnGameStart.Add(function() if SWMChill then SWMChill.sayKills = sayKills end end)
if SWMChill then SWMChill.sayKills = sayKills end

-- ---------------------------------------------------------------- "Mine!" now and then
local function hookCallouts()
    if not BridgeCallout or BridgeCallout.SWMRarer then return BridgeCallout ~= nil end
    BridgeCallout.SWMRarer = true
    pcall(function() BridgeCallout.EVENTS.EvKill.cooldown = 240 end)
    pcall(function() BridgeCallout.EVENTS.EvTaunt.cooldown = 600 end)
    local base = BridgeCallout.kill
    if base then
        BridgeCallout.kill = function(z, ...)
            if ZombRand(4) ~= 0 or not SWMChatty() then return false end   -- only now and then (never if not Chatty)
            return base(z, ...)
        end
    end
    return true
end
if not hookCallouts() then Events.OnGameStart.Add(hookCallouts) end

-- ---------------------------------------------------------------- lines that fit
-- Zombies near you in the last few minutes: no "what a quiet day".
F.dangerAt = -1e9
local dangerTick = 0
Events.OnTick.Add(function()
    dangerTick = dangerTick + 1
    if (dangerTick + 436) % 30 ~= 0 then return end
    local p = getPlayer() if not p then return end
    local c = C()
    local safe = true
    if c.safeAt then safe = c.safeAt(p:getX(), p:getY(), 20) end
    if not safe or (BridgeFight and BridgeFight.target) then F.dangerAt = now() end
end)
local CALM_WORDS = { "quiet", "peaceful", "calm", "boring", "nothing happen", "slow day", "nice out", "lovely day", "relax" }
local CLOSE_CALL = { "That was too close.", "My heart's still going.", "Are you okay? That was a lot.",
                     "Remind me never to do that again.", "Okay. Okay. We're fine. We're fine.", "Did they follow us?" }
local function hookSay()
    if not Bridge or not Bridge.say or Bridge.SWMFitLines then return Bridge ~= nil end
    Bridge.SWMFitLines = true
    local base = Bridge.say
    Bridge.say = function(text, ...)
        if type(text) == "string" and now() - F.dangerAt < secs(180) then
            local low = text:lower()
            for _, w in ipairs(CALM_WORDS) do
                if low:find(w, 1, true) then text = pickL(CLOSE_CALL) break end
            end
        end
        -- a man's (or anyone not a woman's) lines in their own colour, not her mod's pink
        local r, g, bl = 0.95, 0.55, 0.75
        if SWMLineColor then r, g, bl = SWMLineColor() end
        local pink = (r == 0.95 and g == 0.55)
        local plain = type(text) == "string" and Bridge.alive and Bridge.alive()
            and not (BridgeCar and BridgeCar.holdHidden and BridgeCar.holdHidden())
            and not (BridgeData and BridgeData.overheadOk and not BridgeData.overheadOk(text))
        if pink or not plain then return base(text, ...) end
        local ok = pcall(function() Bridge.body:addLineChatElement(text, r, g, bl) end)
        if not ok then return base(text, ...) end
        pcall(function() if BridgeName and BridgeName.spoke then BridgeName.spoke(Bridge.body) end end)
        pcall(function() if BridgeChat and BridgeChat.sayCompanion then BridgeChat.sayCompanion(text) end end)
        return "say body=line"
    end
    return true
end
if not hookSay() then Events.OnGameStart.Add(hookSay) end

-- their mod's OWN lines (greetings, combat calls, "Follow"...) are always pink: give them the right colour too
local function hookSpeak()
    if not Bridge or not Bridge.speakText or Bridge.SWMSpeakColour then return Bridge ~= nil end
    Bridge.SWMSpeakColour = true
    local base = Bridge.speakText
    Bridge.speakText = function(text, ...)
        local r, g, bl = 0.95, 0.55, 0.75
        if SWMLineColor then r, g, bl = SWMLineColor() end
        if r == 0.95 and g == 0.55 then return base(text, ...) end     -- a woman: their mod's pink is right
        local inCar = false
        pcall(function() inCar = BridgeCar ~= nil and BridgeCar.withRed(BridgeData.owner()) and (not Bridge.alive() or BridgeCar.holdHidden()) end)
        local plain = type(text) == "string" and not inCar and Bridge.alive and Bridge.alive()
            and not (BridgeData and BridgeData.overheadOk and not BridgeData.overheadOk(text)) and not Bridge.mp
        if not plain then return base(text, ...) end
        Bridge.lastSpokeAt = Bridge.time
        Bridge.lastSpokeText = tostring(text)
        local ok = pcall(function() Bridge.body:addLineChatElement(text, r, g, bl) end)
        if not ok then return base(text, ...) end
        pcall(function() if BridgeName and BridgeName.spoke then BridgeName.spoke(Bridge.body) end end)
        pcall(function() if BridgeChat and BridgeChat.sayCompanion then BridgeChat.sayCompanion(text) end end)
        return "line"
    end
    -- their line in the car (shown over you as "Name: ...")
    if Bridge.carLine then
        local baseCar = Bridge.carLine
        Bridge.carLine = function(text, ...)
            local r, g, bl = 0.95, 0.55, 0.75
            if SWMLineColor then r, g, bl = SWMLineColor() end
            if r == 0.95 and g == 0.55 then return baseCar(text, ...) end
            local red = BridgeData.owner()
            if BridgeCar == nil or red == nil or not BridgeCar.withRed(red) then return false end
            local name = tostring(Bridge.companionName())
            local line = name .. ": " .. tostring(text)
            if BridgeData.overheadOk and not BridgeData.overheadOk(line) then return baseCar(text, ...) end
            return (pcall(function() red:addLineChatElement(line, r, g, bl) end))
        end
    end
    return true
end
if not hookSpeak() then Events.OnGameStart.Add(hookSpeak) end

-- ---------------------------------------------------------------- out of your way
local asideTick = 0
Events.OnTick.Add(function()
    asideTick = asideTick + 1
    if (asideTick + 449) % 10 ~= 0 then return end
    local c = C()
    if c.on or Bridge == nil then return end
    local p, b, t = getPlayer(), body(), now()
    if not p or not b then return end
    if F.asideUntil then
        if t >= F.asideUntil then
            F.asideUntil = nil
            pcall(function() Bridge.setMode("follow") end)
        end
        return
    end
    if Bridge.mode ~= "follow" or (BridgeFight and BridgeFight.target) then return end
    if math.abs(p:getZ() - b:getZ()) > 0.5 then return end
    local moving = false pcall(function() moving = p:isPlayerMoving() end)
    if not moving then return end
    local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 1.4 or d < 0.01 then return end
    local fx, fy = 0, 0
    pcall(function() local v = p:getForwardDirection() fx, fy = v:getX(), v:getY() end)
    if (fx * dx + fy * dy) / d < 0.7 then return end           -- she's not in front of you
    -- step to the side (whichever side she's already on)
    local sx, sy = -fy, fx
    if sx * dx + sy * dy < 0 then sx, sy = -sx, -sy end
    local tx, ty = b:getX() + sx * 1.6, b:getY() + sy * 1.6
    local sq = getCell():getGridSquare(math.floor(tx), math.floor(ty), math.floor(b:getZ()))
    if not sq or not sq:isFree(false) then
        tx, ty = b:getX() - sx * 1.6, b:getY() - sy * 1.6
        sq = getCell():getGridSquare(math.floor(tx), math.floor(ty), math.floor(b:getZ()))
        if not sq or not sq:isFree(false) then return end
    end
    pcall(function() Bridge.setMode("wait") end)
    local st = Bridge.store
    if st then st.waitX, st.waitY, st.waitZ = sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ() end
    Bridge.target = { x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = sq:getZ() }
    Bridge.targetSince = t
    F.asideUntil = t + secs(1.5)
    if ZombRand(6) == 0 and SWMChatty() then say(pickL({ "Oops, sorry.", "After you.", "Coming through? Go on.", "My bad." })) end
end)

-- ---------------------------------------------------------------- torch beam
-- Her mod lights one big glow at the end of the beam. Make it a narrow beam instead:
-- small lights in a line in front of her, getting a bit wider further out.
local function hookTorch()
    if not (BridgeTorch and BridgeTorch.renderFrame) or BridgeTorch.SWMBeam then return BridgeTorch ~= nil end
    BridgeTorch.SWMBeam = true
    local base = BridgeTorch.renderFrame
    BridgeTorch.renderFrame = function(...)
        base(...)
        pcall(function()
            local cell = getCell()
            for _, L in pairs(BridgeTorch.lamps or {}) do
                if L and L.swmAt ~= L.at and L.sources and L.dir then
                    L.swmAt = L.at
                    local col = { 1, 0.95, 0.8 }
                    pcall(function() col = BridgeTorchShared.CFG.color end)
                    for _, s in ipairs(L.sources) do pcall(function() cell:removeLamppost(s) end) end
                    local rad = math.rad(L.dir)
                    local cx, cy = math.cos(rad), math.sin(rad)
                    local list = {}
                    for i, step in ipairs({ { 2, 2 }, { 4, 3 }, { 6, 4 } }) do
                        local x = math.floor(L.x + cx * step[1] + 0.5)
                        local y = math.floor(L.y + cy * step[1] + 0.5)
                        local src = IsoLightSource.new(x, y, L.z, col[1], col[2], col[3], step[2])
                        src:setActive(true)
                        cell:addLamppost(src)
                        list[i] = src
                    end
                    L.sources = list
                end
            end
        end)
    end
    return true
end
if not hookTorch() then Events.OnGameStart.Add(hookTorch) end

-- ---------------------------------------------------------------- remembering places
local KIND = {
    { "gas", "petrol station" }, { "fuel", "petrol station" }, { "grocer", "shop" }, { "store", "shop" },
    { "shop", "shop" }, { "zippee", "shop" }, { "pharm", "pharmacy" }, { "police", "police station" },
    { "spiffo", "Spiffo's" }, { "restaurant", "restaurant" }, { "diner", "diner" }, { "pizza", "pizza place" },
    { "burger", "burger place" }, { "bar", "bar" }, { "school", "school" }, { "classroom", "school" },
    { "hospital", "hospital" }, { "medical", "clinic" }, { "church", "church" }, { "warehouse", "warehouse" },
    { "garage", "garage" }, { "mechanic", "garage" }, { "motel", "motel" }, { "hotel", "hotel" },
}
local function kindOf(sq)
    local name = ""
    pcall(function() name = (sq:getRoom():getName() or ""):lower() end)
    for _, k in ipairs(KIND) do if name:find(k[1], 1, true) then return k[2] end end
    return "house"
end
local AGAIN = {
    "This %s again?", "I remember this %s.", "We've been in this %s before.", "Oh, this %s. I know this one.",
}
local AGAIN_HOUSE = { "I remember this place.", "We've been here before, haven't we?", "This place again." }
local NEW = { "Never been in here before.", "Ooh, somewhere new.", "Haven't seen this place.", "New place. Stay sharp." }
local HOME = { "Home sweet home.", "Ahh, home.", "Back home. Finally." }
local lastBld, placeTick = nil, 0
Events.OnTick.Add(function()
    placeTick = placeTick + 1
    if (placeTick + 462) % 60 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b or not joined() then return end
    local sq = p:getSquare() if not sq then return end
    local bld = nil pcall(function() bld = sq:getBuilding() end)
    if not bld then lastBld = nil return end
    local def = nil pcall(function() def = bld:getDef() end)
    if not def then return end
    local key = def:getX() .. "," .. def:getY()
    if key == lastBld then return end
    lastBld = key
    -- only if they came in with you (close by, not at home doing their own thing)
    local c = C()
    if c.on then return end
    if math.abs(p:getZ() - b:getZ()) > 1 or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 12 * 12 then return end
    local md = p:getModData()
    md.SWMPlaces = md.SWMPlaces or {}
    local rec = md.SWMPlaces[key]
    local hours = 0 pcall(function() hours = getGameTime():getWorldAgeHours() end)
    local homeKey = nil
    if c.cx then pcall(function()
        local hx, hy, hz = c.cx or (c.home and c.home[1]), c.cy or (c.home and c.home[2]), c.cz or (c.home and c.home[3])
                local hsq = getCell():getGridSquare(hx, hy, hz)
        local hbl = hsq and hsq:getBuilding()
        local hb = hbl and hbl:getDef()
        if hb then homeKey = hb:getX() .. "," .. hb:getY() end
    end) end
    if key == homeKey then
        if ZombRand(2) == 0 then chat(pickL(HOME)) end
    elseif rec and hours - (rec.last or 0) > 6 then
        local kind = kindOf(sq)
        if ZombRand(2) == 0 then
            if kind == "house" then chat(pickL(AGAIN_HOUSE)) else chat(string.format(pickL(AGAIN), kind)) end
        end
    elseif not rec and ZombRand(5) == 0 then
        chat(pickL(NEW))
    end
    md.SWMPlaces[key] = { n = (rec and rec.n or 0) + 1, last = hours }
end)

-- ---------------------------------------------------------------- your skills
-- While you work at a skill near them, they chat about it now and then.
-- When you level up a skill, they celebrate with you.
local SKILL_LINES = {
    { keys = { "chop", "axe", "tree" }, lines = { "Timber! ...Sorry, always wanted to say that.", "You're getting good with that axe.",
        "Careful, don't take your foot off.", "We'll have wood for weeks.", "Swing from the hips!" } },
    { keys = { "saw", "hammer", "build", "carpent", "nail", "barricade", "plank" }, lines = { "Measure twice, cut once.",
        "That's actually looking solid.", "You're a regular builder now.", "Hope that holds. No pressure.", "Need a hand holding that?" } },
    { keys = { "cook", "bake", "fry", "boil", "recipe" }, lines = { "Smells amazing.", "Can I have some?", "Don't burn it!",
        "You'd have made a great chef.", "Save me a bowl." } },
    { keys = { "fish" }, lines = { "Catch anything yet?", "Patience... patience...", "I think something nibbled!",
        "Fish for dinner, then?", "So peaceful out here." } },
    { keys = { "forage" }, lines = { "Find anything good?", "Ooh, berries?", "Don't eat the weird mushrooms.", "Eyes on the ground!" } },
    { keys = { "plow", "seed", "harvest", "farm", "dig", "water" }, lines = { "A proper garden. Nice.", "Grow, little plants, grow!",
        "We'll have veggies soon.", "Getting your hands dirty, I like it." } },
    { keys = { "bandage", "disinfect", "splint", "stitch", "suture", "removeglass", "removebullet", "medical" }, lines = {
        "Hold still, let them work.", "That looks like it hurts.", "You're good at this.", "Keep it clean." } },
    { keys = { "mechanic", "installpart", "uninstallpart", "repairpart", "tire" }, lines = { "Need a wrench?",
        "She'll run like new.", "Don't lose any bolts.", "Grease monkey!", "I can hear it purring already." } },
    -- (working out: they join in and have their own lines, see StayWithMeWorkout.lua)
    { keys = { "tailor", "sew", "patch", "stitchclothing", "repairclothing" }, lines = { "Neat stitches.", "Can you fix my jacket after?",
        "Look at you, all crafty." } },
    { keys = { "weld", "metal", "blowtorch" }, lines = { "Don't look at the light!", "Sparks everywhere!", "Proper metalwork, nice." } },
    { keys = { "electr", "generator", "dismantle", "radio" }, lines = { "Don't electrocute yourself.", "Red wire or blue wire?",
        "You know what you're doing... right?" } },
    { keys = { "trap" }, lines = { "Something'll walk into that.", "Sneaky. I like it." } },
    { keys = { "butcher", "skin", "gut" }, lines = { "Ew. Ew. Okay, it's food.", "I'll look away for this bit." } },
}
local skillTick, skillNext = 0, 0
Events.OnTick.Add(function()
    skillTick = skillTick + 1
    if (skillTick + 475) % 120 ~= 0 then return end
    local p, b, t = getPlayer(), body(), now()
    if not p or not b or not joined() or t < skillNext then return end
    if BridgeFight and BridgeFight.target then return end
    if p:getVehicle() then return end   -- driving: no mechanic chat
    if math.abs(p:getZ() - b:getZ()) > 0.5 or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 10 * 10 then return end
    local typ = nil
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(p)
        local a = q and q.queue and q.queue[1]
        if a then typ = tostring(a.Type or ""):lower() end
    end)
    if not typ or typ == "" or typ:find("walk") or typ:find("pathfind") then return end
    for _, sk in ipairs(SKILL_LINES) do
        for _, k in ipairs(sk.keys) do
            if typ:find(k, 1, true) then
                if ZombRand(3) == 0 and SWMChatty() then say(pickL(sk.lines)) end
                skillNext = t + secs(rnd(45, 90))
                return
            end
        end
    end
end)
local LEVEL_UP = { "Level up! Look at you!", "You're getting so good at %s!", "Woo! %s just got better!",
    "Nice! Your %s is coming along.", "Ooh, someone's improving at %s.", "High five! ...Okay, air five. %s!" }
Events.LevelPerk.Add(function(chr, perk, level, increased)
    if increased == false then return end
    local p, b = getPlayer(), body()
    if chr ~= p or not b or not joined() or not SWMChatty() then return end
    if math.abs(p:getZ() - b:getZ()) > 1 or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 20 * 20 then return end
    local name = "that"
    pcall(function() name = perk:getName() end)
    if name == nil or name == "" then pcall(function() name = tostring(perk) end) end
    local line = pickL(LEVEL_UP):gsub("%%s", tostring(name))
    say(line)
    pcall(function() if SWMChill and SWMChill.voice then SWMChill.voice(ZombRand(2) == 0 and "Cheer" or "Woohoo") end end)
end)

log("ready: fight style, no kill stealing, kill count, step aside, torch beam, places")

-- ---------------------------------------------------------------- locked doors: only what you could open
-- Her mod lets her unlock any locked door as long as she's indoors. That opened safe rooms and keyed
-- doors from the hallway side. Now: a locked door inside a building (room to room) stays shut unless
-- you carry its key. A locked front/back door she can still open from the inside, like you can.
local function playerHasKey(door)
    local yes = false
    pcall(function()
        local id = door:getKeyId()
        if id and id ~= -1 then yes = getPlayer():getInventory():haveThisKeyId(id) end
    end)
    return yes
end
local function lockedForYou(b, door)
    local locked = false
    pcall(function()
        locked = door:isLocked() or door:isLockedByKey()
            or (door.isLockedByPadlock and door:isLockedByPadlock())
            or (door.getLockedByCode and door:getLockedByCode() > 0)
    end)
    if not locked or playerHasKey(door) then return false end
    local a, o = nil, nil
    pcall(function() a, o = door:getSquare(), door:getOppositeSquare() end)
    local ra = a and a:getRoom() or nil
    local ro = o and o:getRoom() or nil
    -- front or back door (one side is outdoors): fine from the indoor side
    if (ra == nil) ~= (ro == nil) then
        local here = nil pcall(function() here = b:getCurrentSquare():getRoom() end)
        return here == nil
    end
    -- at home, doors between rooms are her own doors: she can always open them
    if C().on then return false end
    return true   -- room to room (safe rooms, offices, keyed doors): no key, no entry
end
-- outside (garden, drive): a garage door is a way IN (he lets himself in and shuts it behind him)
local function outsideNow(b)
    local out = false
    pcall(function() out = b:getCurrentSquare():getRoom() == nil end)
    return out
end
local function hookLockedDoors()
    if not (BridgeMove and BridgeMove.openDoor and BridgeMove.doorOpenable) then return false end
    if BridgeMove.SWMLockHooked then return true end
    BridgeMove.SWMLockHooked = true
    local baseOpen, baseOk = BridgeMove.openDoor, BridgeMove.doorOpenable
    BridgeMove.openDoor = function(b, object, ...)
        if object and C().on and not outsideNow(b) then
            local garage = false pcall(function() garage = IsoDoor.getGarageDoorIndex(object) > 0 and not object:IsOpen() end)
            if garage then BridgeMove.obstacle = "garage door shut" BridgeMove.doorWay = nil return false end
        end
        if object and C().boarded and C().boarded(object) then
            BridgeMove.obstacle = "door boarded"
            BridgeMove.doorWay = nil
            pcall(function() BridgeMove.blacklistDoor(b, object, "boarded") end)
            return false
        end
        if object and lockedForYou(b, object) then
            BridgeMove.obstacle = "door locked"
            BridgeMove.doorWay = nil
            BridgeMove.noDoorUntil = Bridge.time + 1800
            pcall(function() BridgeMove.blacklistDoor(b, object, "locked") end)
            return false
        end
        local r = baseOpen(b, object, ...)
        if r ~= false and C().on then
            F.openedDoors = F.openedDoors or {}
            F.openedDoors[object] = true
        end
        return r
    end
    BridgeMove.doorOpenable = function(b, object, ...)
        if object and lockedForYou(b, object) then return false end
        if object and C().boarded and C().boarded(object) then return false end   -- planks / metal sheet: not a way
        if object and C().on and not outsideNow(b) then   -- at home: a shut garage door stays shut (unless he's outside, letting himself in)
            local garage = false pcall(function() garage = IsoDoor.getGarageDoorIndex(object) > 0 and not object:IsOpen() end)
            if garage then return false end
        end
        return baseOk(b, object, ...)
    end
    return true
end
if not hookLockedDoors() then Events.OnGameStart.Add(hookLockedDoors) end

-- at home the base stays shut: a door she opened to the outside gets closed behind her
local doorTick = 0
Events.OnTick.Add(function()
    doorTick = doorTick + 1
    if (doorTick + 133) % 60 ~= 0 or not F.openedDoors then return end
    local b, p = body(), getPlayer()
    if not b or not p or not C().on then F.openedDoors = nil return end
    for door, _ in pairs(F.openedDoors) do
        local keep = false
        pcall(function()
            local sq = door:getSquare()
            local open = door:IsOpen()
            if not sq or not open then return end   -- already shut (or gone): forget it
            local x, y = sq:getX() + 0.5, sq:getY() + 0.5
            local herD = dist2(b:getX(), b:getY(), x, y)
            local youD = dist2(p:getX(), p:getY(), x, y)
            if herD < 2 * 2 or (youD < 3 * 3 and math.abs(p:getZ() - sq:getZ()) < 1) then keep = true return end   -- still in the doorway / you're using it
            -- only doors to the outside (or between rooms she just walked through)
            if SWMQuietToggleDoor then SWMQuietToggleDoor(door) else door:ToggleDoor(p) end   -- quiet, the creak plays at the door (not in your ears)
        end)
        if not keep then F.openedDoors[door] = nil end
    end
end)

-- your own "Wait here" always wins: Go get them won't pull them back to you afterwards
local function hookWaitOrder()
    if not (BridgeMenu and BridgeMenu.onWait) or BridgeMenu.SWMWaitHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMWaitHooked = true
    local base = BridgeMenu.onWait
    BridgeMenu.onWait = function(...)
        if F.boost then F.boost.noFollow = true end
        pcall(function() if SWMBatch then SWMBatch.ourWait = nil end end)
        F.asideUntil = nil   -- a "step aside" ending must not pull them back to you
        pcall(function() local c = C() c.buddyAt, c.buddyStill, c.buddyOwnWait, c.buddy = nil, nil, nil, false end)   -- nor the "wander round you" logic
        local r = base(...)
        SWMWaitHold.on = true   -- from now on nothing but you can call them back
        return r
    end
    return true
end
if not hookWaitOrder() then Events.OnGameStart.Add(hookWaitOrder) end

-- "Wait here" holds until YOU give another order: any automatic switch back to follow is ignored
SWMWaitHold = SWMWaitHold or { on = false }
function SWMWaitHold.clear() SWMWaitHold.on = false end
local function hookWaitHold()
    if not (Bridge and Bridge.setMode and BridgeMenu) then return false end
    if Bridge.SWMHoldHooked then return true end
    Bridge.SWMHoldHooked = true
    local baseSet = Bridge.setMode
    Bridge.setMode = function(mode, ...)
        if SWMWaitHold.on and mode == "follow" and Bridge.alive and Bridge.alive() then
            log("wait here: ignored an automatic call back")
            return "waiting"
        end
        return baseSet(mode, ...)
    end
    -- your own orders end the hold
    for _, name in ipairs({ "onCall", "onFollow", "onRest", "onCombat", "onGoodbye", "onJobChopTree", "onJobCleanUp",
                            "onJobClearPlants", "onJobLootArea", "onLootThis", "onSitThis", "onCutTree" }) do
        local b2 = BridgeMenu[name]
        if b2 then BridgeMenu[name] = function(...) SWMWaitHold.on = false return b2(...) end end
    end
    if Bridge.call then local bc = Bridge.call Bridge.call = function(...) SWMWaitHold.on = false return bc(...) end end
    for _, name in ipairs({ "lootFloor", "trunk" }) do
        local fn = SWMBatch and SWMBatch[name]
        if fn then SWMBatch[name] = function(...) SWMWaitHold.on = false return fn(...) end end
    end
    local c = C()
    if c.start then local cs = c.start c.start = function(...) SWMWaitHold.on = false return cs(...) end end
    return true
end
if not hookWaitHold() then Events.OnGameStart.Add(hookWaitHold) end

-- "Come with me" also calls off Go get them: back to your side, back to your normal fight style
function F.cancelBoost()
    local B = F.boost if not B then return end
    F.boost = nil
    pcall(function() local c = C() c.patrol = nil end)
    pcall(function() Bridge.setCombat(B.prev) end)
    applyStyle(currentStyle())
    pcall(function() BridgeFight.target, BridgeFight.state = nil, "idle" end)
    log("go get them: called off")
end
local function hookComeBack()
    if not (BridgeMenu and BridgeMenu.onFollow) or BridgeMenu.SWMComeHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMComeHooked = true
    local base = BridgeMenu.onFollow
    BridgeMenu.onFollow = function(...) F.cancelBoost() return base(...) end
    return true
end
if not hookComeBack() then Events.OnGameStart.Add(hookComeBack) end

-- you get in a car: "Wait here" ends, they come with you
local carHoldTick = 0
Events.OnTick.Add(function()
    carHoldTick = carHoldTick + 1
    if (carHoldTick + 77) % 30 ~= 0 or not SWMWaitHold or not SWMWaitHold.on then return end
    local p = getPlayer()
    local inCar = false pcall(function() inCar = p:getVehicle() ~= nil end)
    if inCar then
        SWMWaitHold.on = false
        pcall(function() if BridgeMenu and BridgeMenu.onFollow then BridgeMenu.onFollow() end end)
        log("you got in a car: wait here ended")
    end
end)

-- in the car without them inside: no lines floating by the road (they go to the car chat instead)
local function hookCarLines()
    if not (Bridge and Bridge.say) or Bridge.SWMCarSayHooked then return Bridge ~= nil end
    Bridge.SWMCarSayHooked = true
    local base = Bridge.say
    Bridge.say = function(text, ...)
        local inCar = false pcall(function() inCar = getPlayer():getVehicle() ~= nil end)
        if inCar and Bridge.alive and Bridge.alive() then
            pcall(function() if Bridge.carLine then Bridge.carLine(text) end end)
            return "say body=car (hidden while you drive)"
        end
        return base(text, ...)
    end
    return true
end
if not hookCarLines() then Events.OnGameStart.Add(hookCarLines) end
