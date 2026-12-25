--[[
    Stay With Me - how you meet them (sandbox page "Stay With Me: Sim Life").
      Normal         : with you from the start (Stay With Me's own way).
      Story find     : a while after you start you hear someone crying in a house nearby.
                       Find them and ask them to join you.
      Friend in a box / bottle : a rare box or bottle turns up in loot. Open it, someone climbs out,
                       and you choose to keep them or not.
    Until they've joined you, their menu only offers "Ask them to join you", the ` key arrow
    doesn't work and no order keys work.
]]
SWMLife = SWMLife or {}
local L = SWMLife
local TAG = "[SWMLife] "
local function log(m) print(TAG .. tostring(m)) end

local function sv(name, default)
    local v = nil
    pcall(function() v = SandboxVars.SWMLife[name] end)
    if v == nil then return default end
    return v
end
L.MODE = { [1] = "normal", [2] = "story", [3] = "surprise" }
function L.mode() return L.MODE[sv("MeetMode", 1)] or "normal" end

local function md()
    local p = getPlayer()
    if not p then return {} end
    local d = p:getModData()
    d.SWMLife = d.SWMLife or {}
    return d.SWMLife
end
function L.met()
    if L.mode() == "normal" then return true end
    return md().met == true
end
local lastWarn = 0
local function warn(chr, text)
    if getTimestampMs() - lastWarn < 3000 then return end
    lastWarn = getTimestampMs()
    pcall(function() SWMHalo(chr, text) end)
end
local function setMet()
    md().met = true
    log("they joined you")
end

local function say(t) pcall(function() Bridge.say(t) end) end
local function sayL(l) say(l[1 + ZombRand(#l)]) end
local function store() return Bridge and Bridge.store end
local function alive() local a = false pcall(function() a = Bridge.alive() end) return a end
local function isMale() local m = false pcall(function() m = BridgeData.isMale(Bridge.store) end) return m end

-- ------------------------------------------------------------------ who they are
-- 1 = make them myself (look editor), 2 = random
local function hookGender()
    if not (Bridge and Bridge.pickStartGender) or Bridge.SWMGenderHooked then return Bridge ~= nil end
    Bridge.SWMGenderHooked = true
    local base = Bridge.pickStartGender
    Bridge.pickStartGender = function(...)
        local g = sv("Who", 1)
        local st = store()
        if g ~= 2 or not st then return base(...) end
        local never = false pcall(function() never = BridgeData.neverSpawned(st) end)
        if not never then return false end
        if st.SWMGenderSet then return false end
        local pick = ZombRand(2) == 0 and "male" or "female"
        st.gender = pick
        st.SWMGenderSet = true
        log("they'll be " .. pick)
        return true
    end
    return true
end
if not hookGender() then Events.OnGameStart.Add(hookGender) end

-- ------------------------------------------------------------------ hold them back until found
-- In story / box / bottle mode they don't appear at the start.
local function holdBack()
    local st = store()
    if not st then return end
    st.want = false
    if alive() then
        pcall(function() Bridge.saveOutfit() end)
        Bridge.despawnByCommand = true
        pcall(function() Bridge.despawn() end)
        Bridge.despawnByCommand = false
        log("held back until you find them")
    end
end

-- ------------------------------------------------------------------ story find
local CRY = {
    "Please... is someone there?", "Help me... please...", "I can't do this anymore...",
    "Don't hurt me! Please!", "Are you real? Are you... alive?",
}
local JOIN = {
    "You'd... take me with you? Okay. Okay, yes.", "I thought I was going to die in here. Thank you.",
    "I'll pull my weight, I promise.", "You saved me. I won't forget that.",
}
local LEAVE = { "Oh. Right. Okay...", "Fine. I'll manage. I always do.", "Please... come back if you change your mind." }

local function pickHouse(p)
    local cell = getCell()
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), 0
    local myB = p:getSquare() and p:getSquare():getBuilding()
    for _ = 1, 200 do
        local r = 25 + ZombRand(45)
        local a = ZombRand(360) * math.pi / 180
        local x, y = px + math.floor(math.cos(a) * r), py + math.floor(math.sin(a) * r)
        local sq = cell:getGridSquare(x, y, pz)
        if sq and sq:getRoom() and sq:getBuilding() and sq:getBuilding() ~= myB and sq:isFree(false) and not sq:isOutside() then
            return sq
        end
    end
end

local function direction(p, x, y)
    local dx, dy = x - p:getX(), y - p:getY()
    local ang = math.deg(math.atan2(dy, dx))   -- 0 = east, 90 = south (world)
    local names = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }
    local i = math.floor(((ang + 360 + 22.5) % 360) / 45) + 1
    return names[i]
end

local function startStory(p)
    local sq = pickHouse(p)
    if not sq then return false end
    local st = store()
    if not st then return false end
    local d = md()
    d.story = { x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = sq:getZ(), stage = "waiting" }
    -- let Stay With Me bring them in at that house (it spawns them when you get close)
    pcall(function() Bridge.setMode("wait") end)
    st.mode, st.waitX, st.waitY, st.waitZ = "wait", d.story.x, d.story.y, d.story.z
    st.want = true
    log("story: they're in a house at " .. sq:getX() .. "," .. sq:getY())
    return true
end

-- ------------------------------------------------------------------ friend in a box / bottle
local function dialog(p, text, yesText, noText, onYes, onNo)
    local w, h = 400, 160
    local x = getCore():getScreenWidth() / 2 - w / 2
    local y = getCore():getScreenHeight() / 2 - h / 2
    local ok = pcall(function()
        local m = ISModalDialog:new(x, y, w, h, text, true, nil, function(_, button)
            if button.internal == "YES" then onYes() else onNo() end
        end, p:getPlayerNum())
        m:initialise()
        m:addToUIManager()
        pcall(function() m.yes:setTitle(yesText) m.no:setTitle(noText) end)
    end)
    return ok
end

-- together or just friends? asked once, right after man or woman (skipped when the server says "Just friends only")
function L.askRel(p, after)
    after = after or function() end
    local mode = 1
    pcall(function() mode = SandboxVars.SWMLife.Relationship or 1 end)
    if mode == 2 or not p then pcall(function() if p then p:getModData().SWMTogether = nil end end) after() return end
    local shown = dialog(p, "Are you two together, or just friends?\n\nTogether: they share your bed.\nJust friends: they get their own room.",
        "Together", "Just friends",
        function() pcall(function() p:getModData().SWMTogether = true end) after() end,
        function() pcall(function() p:getModData().SWMTogether = nil end) after() end)
    if not shown then after() end
end

local function spawnFromBox(p, how)
    local st = store()
    if not st then return end
    md().opened = true
    st.want = true
    pcall(function() Bridge.call() end)
    local msg = (how == "box" and "You open the box... and someone climbs out!")
        or (how == "smash" and "The bottle shatters... smoke everywhere, and someone is standing there!")
        or "You pull the cork... smoke pours out, and someone is standing in front of you!"
    pcall(function() SWMHalo(p, msg) end)
    setMet()
    pcall(function() Bridge.setMode("follow") end)
    L.joinLineAt = getTimestampMs() + 2500
    L.hello = true
end

-- you made them: they climb out once you close the look editor
L.waitEditor = nil
Events.OnTick.Add(function()
    local W = L.waitEditor
    if not W then return end
    local open = BridgeAppearance and BridgeAppearance.instance ~= nil
    if open then W.seen = true return end
    if W.seen or getTimestampMs() - W.at > 3000 then
        L.waitEditor = nil
        spawnFromBox(W.p, W.how)
    end
end)

local function openFriend(item, p, how)
    if L.met() or md().usedSurprise then warn(p, "You've already got someone. One box, one person.") return end
    md().usedSurprise = true
    local inv = item:getContainer()
    pcall(function() inv:Remove(item) end)
    if not store() then return end
    -- who climbs out? (a quick choice, not a big menu)
    local function random()
        pcall(function() L.newRandomPerson() end)
        spawnFromBox(p, how)
    end
    local function make(g)
        L.allowGender = true
        pcall(function() Bridge.setGender(g) end)
        L.allowGender = false
        local st = store()
        if st then st.outfitGiven, st.saved = nil, nil end
        L.waitEditor = { p = p, how = how, at = getTimestampMs() }
        if BridgeAppearance and BridgeAppearance.open then pcall(function() BridgeAppearance.open() end) end
    end
    local shown = dialog(p, "Who's inside?", "Make them myself", "Random",
        function()
            local ok = dialog(p, "Man or woman?", "Man", "Woman",
                function() L.askRel(p, function() make("male") end) end,
                function() L.askRel(p, function() make("female") end) end)
            if not ok then make("female") end
        end,
        function() L.askRel(p, random) end)
    if not shown then random() end
end

-- opening takes a moment, with its own motion: ripping the box open, working the cork out, or smashing it
require "TimedActions/ISBaseTimedAction"
SWMOpenFriendAction = ISBaseTimedAction:derive("SWMOpenFriendAction")
function SWMOpenFriendAction:isValid()
    return self.item ~= nil and self.character:getInventory():contains(self.item)
end
function SWMOpenFriendAction:start()
    local anim = (self.how == "box") and "RipSheets" or "Craft"
    pcall(function() self:setActionAnim(anim) end)
    pcall(function() self:setOverrideHandModels(nil, self.item) end)
    local snd = (self.how == "box" and "OpenPresentLarge") or (self.how == "smash" and "SmashStoneHit") or "OpenPouch"
    pcall(function() self.character:playSound(snd) end)
end
function SWMOpenFriendAction:update()
    pcall(function() self.item:setJobDelta(self:getJobDelta()) end)
end
function SWMOpenFriendAction:stop()
    pcall(function() self.item:setJobDelta(0) end)
    ISBaseTimedAction.stop(self)
end
function SWMOpenFriendAction:perform()
    pcall(function() self.item:setJobDelta(0) end)
    local snd = (self.how == "box" and "OpenParcelMedium") or (self.how == "smash" and "BreakGlassItem") or "OpenPouch"
    pcall(function() self.character:playSound(snd) end)
    openFriend(self.item, self.character, self.how)
    ISBaseTimedAction.perform(self)
end
function SWMOpenFriendAction:complete() return true end
function SWMOpenFriendAction:getDuration() return 150 end
function SWMOpenFriendAction:new(character, item, how)
    local o = ISBaseTimedAction.new(self, character)
    o.item, o.how = item, how
    o.maxTime = 150
    o.stopOnWalk, o.stopOnRun = true, true
    return o
end
local function startOpening(p, item, how)
    pcall(function() ISInventoryPaneContextMenu.transferIfNeeded(p, item) end)
    ISTimedActionQueue.add(SWMOpenFriendAction:new(p, item, how))
end
L.startOpening = startOpening

Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
    local p = getSpecificPlayer(playerNum)
    for _, v in ipairs(items) do
        local item = v
        if type(v) == "table" and v.items then item = v.items[1] end
        if item and item.getFullType then
            local t = item:getFullType()
            if t == "SWMLife.FriendBox" or t == "SWMLife.FriendBottle" then
                log("menu for " .. t .. " (met=" .. tostring(L.met()) .. ", used=" .. tostring(md().usedSurprise) .. ")")
                local opts = t == "SWMLife.FriendBox" and { { "Open the box", "box" } }
                    or { { "Uncork the bottle", "bottle" } }
                for _, o2 in ipairs(opts) do
                    if L.met() or md().usedSurprise then
                        local o = context:addOptionOnTop(o2[1], item, nil)
                        o.notAvailable = true
                        local tip = ISToolTip:new() tip:initialise() tip:setVisible(false)
                        tip.description = "You already have someone with you."
                        o.toolTip = tip
                    else
                        context:addOptionOnTop(o2[1], item, function(it) startOpening(p, it, o2[2]) end)
                    end
                end
                return
            end
        end
    end
end)

-- rare in loot, only while you haven't got anyone yet
-- (the boxes/bottles are put in loot by StayWithMeLifeLoot.lua in media/lua/server,
--  so it also works on multiplayer servers)

-- ------------------------------------------------------------------ one box, one person
-- You can only ever open ONE (box or bottle), only while nobody is with you, and you can't
-- carry more than one: picking up another one is blocked, extras get dropped.
local FRIEND = { ["SWMLife.FriendBox"] = true, ["SWMLife.FriendBottle"] = true }
function L.isFriendItem(item) return item ~= nil and item.getFullType ~= nil and FRIEND[item:getFullType()] == true end
local function friendItems(chr)
    local found = {}
    pcall(function()
        local inv = chr:getInventory()
        for t in pairs(FRIEND) do
            local list = inv:getAllTypeRecurse(t)
            for i = 0, list:size() - 1 do table.insert(found, list:get(i)) end
        end
    end)
    return found
end
function L.mayHaveBox(chr)
    if L.met() or md().usedSurprise then return false end
    return #friendItems(chr) == 0
end
local function hookTransfer()
    if not ISInventoryTransferAction or ISInventoryTransferAction.SWMLifeHooked then return ISInventoryTransferAction ~= nil end
    ISInventoryTransferAction.SWMLifeHooked = true
    local base = ISInventoryTransferAction.isValid
    ISInventoryTransferAction.isValid = function(self, ...)
        if self.item and L.isFriendItem(self.item) and self.character == getPlayer() then
            local toMe = false
            pcall(function() toMe = self.destContainer and self.destContainer:isInCharacterInventory(self.character) end)
            local fromMe = false
            pcall(function() fromMe = self.srcContainer and self.srcContainer:isInCharacterInventory(self.character) end)
            if toMe and not fromMe and not L.mayHaveBox(self.character) then
                warn(self.character, (L.met() or md().usedSurprise) and "You've already got someone. One box, one person."
                    or "You can only carry one of these.")
                return false
            end
            -- no storing it for later: it stays on you (not in a box, a car, the floor or someone else)
            if fromMe and not toMe then
                warn(self.character, "Keep it on you. One box, one person.")
                return false
            end
        end
        return base(self, ...)
    end
    return true
end
if not hookTransfer() then Events.OnGameStart.Add(hookTransfer) end
-- dropping it is storing it too
local function hookDrop()
    for _, A in ipairs({ ISDropItemAction or false, ISDropWorldItemAction or false }) do
        if A and A.isValid and not A.SWMLifeHooked then
            A.SWMLifeHooked = true
            local base = A.isValid
            A.isValid = function(self, ...)
                if self.item and L.isFriendItem(self.item) then
                    warn(self.character or getPlayer(), "Keep it on you. One box, one person.")
                    return false
                end
                return base(self, ...)
            end
        end
    end
end
hookDrop()
Events.OnGameStart.Add(hookDrop)

-- ------------------------------------------------------------------ until they've joined you
-- Their menu only has "Ask them to join you" / "Leave them".
local function hookMenu()
    if not (BridgeMenu and BridgeMenu.fill) or BridgeMenu.SWMLifeHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMLifeHooked = true
    local base = BridgeMenu.fill
    BridgeMenu.fill = function(context, playerNum, fromIcon)
        if L.met() then return base(context, playerNum, fromIcon) end
        local s = md().story
        if s and not s.sceneDone then
            pcall(function()
                local o = context:addOption("They're too scared to talk... get closer", nil, nil)
                o.notAvailable = true
            end)
            return
        end
        pcall(function()
            context:addOption("Ask them to join you", nil, function()
                setMet()
                local d = md() if d.story then d.story.stage = "joined" end
                pcall(function() Bridge.setPose(nil) end)
                pcall(function() Bridge.setMode("follow") end)
                sayL(JOIN)
            end)
            context:addOption("Leave them", nil, function() sayL(LEAVE) end)
        end)
    end
    return true
end
if not hookMenu() then Events.OnGameStart.Add(hookMenu) end

-- their mod's own chatter ("Follow", greetings...) stays quiet until they've joined
local function hookSpeak()
    if not Bridge or not Bridge.speak or Bridge.SWMLifeSpeak then return Bridge ~= nil end
    Bridge.SWMLifeSpeak = true
    local base = Bridge.speak
    Bridge.speak = function(...) if not L.met() then return "quiet (not joined yet)" end return base(...) end
    return true
end
if not hookSpeak() then Events.OnGameStart.Add(hookSpeak) end

-- "Can I stay with you?"  ->  Come stay with me / No, go away  (+ "Are you sure?" on go away)
local function joinNow()
    L.asking = false
    setMet()
    local d = md() if d.story then d.story.stage = "joined" end
    pcall(function() Bridge.setPose(nil) end)
    pcall(function() Bridge.setMode("follow") end)
    sayL(JOIN)
end
local function sendAway()
    L.asking = false
    sayL(LEAVE)
    pcall(function() Bridge.goodbye() end)
    -- someone else may turn up later
    local d = md()
    local hours = 0 pcall(function() hours = getGameTime():getWorldAgeHours() end)
    d.story = nil
    d.storyAt = hours + sv("NextFindHours", 24)
    -- "Random": the next one is always a new person (sometimes the other sex)
    if sv("Who", 1) == 2 then d.newPerson = true end
end

-- "Leave me alone": send them away mid-game so someone new can turn up (asks first)
local DISMISS = { "Oh... okay. I get it. Take care of yourself.", "Fine. I'll go. Good luck out there.",
                  "Right. Bye, then.", "I hope you find what you're looking for." }
local function dismissNow()
    local c = SWMChill
    if c then
        if c.on and c.stop then c.stop(true) end
        c.home = nil
        pcall(function() getPlayer():getModData().SWMHome = nil end)
        c.buddy = false
    end
    sayL(DISMISS)
    -- walk away from you, speed up, and only disappear once they're well away
    local p, b = getPlayer(), Bridge.body
    if alive() and p and b then
        local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
        local d = math.sqrt(dx * dx + dy * dy)
        if d < 0.5 then dx, dy, d = 1, 0, 1 end
        L.leaving = { at = getTimestampMs(), tx = b:getX() + dx / d * 40, ty = b:getY() + dy / d * 40, tz = b:getZ() }
        pcall(function() Bridge.setMode("wait") end)
    else
        pcall(function() Bridge.goodbye() end)
    end
    local d = md()
    local hours = 0 pcall(function() hours = getGameTime():getWorldAgeHours() end)
    d.met = nil
    d.usedSurprise = nil          -- surprise boxes: the only way to meet someone new is another box
    d.opened = nil
    d.story = nil
    d.storyAt = hours + sv("NextFindHours", 24)   -- story find: someone new later
    d.freshNext = true            -- join with you: a new person next time you call
    if sv("Who", 1) == 2 then d.newPerson = true end
    log("sent away with Leave me alone")
end
-- "Join with you": you started together, so you're stuck with each other (no Leave me alone)
function L.canDismiss() return L.mode() ~= "normal" end
function L.dismiss()
    local p = getPlayer() if not p then return end
    if not L.canDismiss() then
        pcall(function() SWMHalo(p, "You started together. You're stuck with each other!") end)
        return
    end
    local how = L.mode() == "surprise" and "The only way to meet someone new is to find another surprise box or bottle."
        or "Someone new will turn up later. Listen out for them."
    local shown = dialog(p, "Leave me alone?\n\nThey'll leave for good.\n" .. how, "Yes, leave me alone", "No, stay",
        dismissNow, function() end)
    if not shown then dismissNow() end
end
-- join with you: calling someone after "Leave me alone" brings a new person
local function hookCall()
    if not (BridgeMenu and BridgeMenu.onCall) or BridgeMenu.SWMFreshCall then return BridgeMenu ~= nil end
    BridgeMenu.SWMFreshCall = true
    local base = BridgeMenu.onCall
    BridgeMenu.onCall = function(...)
        local d = md()
        if d.freshNext then
            d.freshNext = nil
            if sv("Who", 1) == 2 then pcall(function() L.newRandomPerson() end)
            else d.openEditorWhenHere = true end
        end
        return base(...)
    end
    return true
end
if not hookCall() then Events.OnGameStart.Add(hookCall) end
-- the walk-away after "Leave me alone"
local leaveTick = 0
Events.OnTick.Add(function()
    local Lv = L.leaving
    if not Lv then return end
    leaveTick = leaveTick + 1
    if (leaveTick + 488) % 15 ~= 0 then return end
    local p, b = getPlayer(), alive() and Bridge.body
    if not p or not b then L.leaving = nil return end
    local secs = (getTimestampMs() - Lv.at) / 1000
    Bridge.target = { x = Lv.tx, y = Lv.ty, z = Lv.tz }
    Bridge.targetSince = Bridge.time
    local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = Lv.tx, Lv.ty, Lv.tz end
    if BridgeMove then BridgeMove.forcedWalk = (secs < 3) and "Walk" or "Run" end
    local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
    local seen = true pcall(function() seen = p:CanSee(b) end)
    -- stuck on a gate / fence: don't stand there for ages, just go
    if not Lv.mx or (b:getX() - Lv.mx) ^ 2 + (b:getY() - Lv.my) ^ 2 > 0.5 * 0.5 then
        Lv.mx, Lv.my, Lv.movedAt = b:getX(), b:getY(), getTimestampMs()
    end
    local stuck = secs > 3 and getTimestampMs() - (Lv.movedAt or getTimestampMs()) > 4000
    if (dx * dx + dy * dy > 18 * 18 and not seen) or dx * dx + dy * dy > 30 * 30 or secs > 25 or stuck then
        L.leaving = nil
        if BridgeMove then BridgeMove.forcedWalk = nil end
        pcall(function() Bridge.goodbye() end)
    end
end)

local editTick = 0
Events.OnTick.Add(function()
    editTick = editTick + 1
    if (editTick + 501) % 60 ~= 0 then return end
    local d = md()
    if d.openEditorWhenHere and alive() then
        d.openEditorWhenHere = nil
        pcall(function() BridgeAppearance.open() end)
    end
end)

-- make the waiting companion a brand-new random person: sex, body, hair, colour, name, clothes
function L.newRandomPerson()
    local st = store() if not st then return end
    local g = ZombRand(2) == 0 and "male" or "female"
    st.gender = g
    local app
    if g == "male" then st.male = {} app = st.male
    else
        for _, k in ipairs({ "skin", "hair", "hairColor", "face", "details", "muscle", "makeup" }) do st[k] = nil end
        app = st
    end
    pcall(function()
        local skins = BridgeData.skinsFor(g)
        app.skin = skins[1 + ZombRand(#skins)]
    end)
    pcall(function()
        local hairs = BridgeAppearance.Catalog.hairEntries()
        local h = hairs[1 + ZombRand(#hairs)]
        app.hair = type(h) == "table" and (h.id or h.name or h[1]) or h
    end)
    pcall(function()
        local cols = BridgeAppearance.Catalog.hairColorPresets()
        local c = cols[1 + ZombRand(#cols)]
        if type(c) == "table" then app.hairColor = { r = c.r or c[1], g = c.g or c[2], b = c.b or c[3] } end
    end)
    pcall(function()
        local n = SurvivorFactory.getRandomForename(g == "female")
        if n and n ~= "" then if g == "male" then st.maleName = n else st.name = n end end
    end)
    st.outfitGiven, st.saved = nil, nil
    log("a new random person: " .. g)
end
function L.askToStay(p)
    L.asking = true
    say(({ "Can I... can I stay with you?", "Please. Can I come with you?", "I don't want to be alone anymore. Can I stay with you?" })[1 + ZombRand(3)])
    local shown = dialog(p, "They look at you, scared.\n\n\"Can I stay with you?\"", "Come stay with me", "No, go away",
        function() joinNow() L.askRel(p) end,
        function()
            -- safety: no misclicks
            dialog(p, "Are you sure?\n\nThey'll leave and you might never see them again.", "Yes, go away", "No, wait!",
                sendAway,
                function() L.askToStay(p) end)
        end)
    if not shown then joinNow() end
end

-- ------------------------------------------------------------------ the clock
local tick, hintAt = 0, 0
Events.OnTick.Add(function()
    tick = tick + 1
    if (tick + 514) % 60 ~= 0 then return end
    local p = getPlayer()
    if not p or not store() then return end
    if L.joinLineAt and getTimestampMs() >= L.joinLineAt and alive()
        and not (BridgeAppearance and BridgeAppearance.instance) then
        L.joinLineAt = nil
        local function s(t) if SWMChill and SWMChill.say then SWMChill.say(t) else say(t) end end
        s(({ "Hello? ...Oh. Hi.", "Hi! Wow. Hi.", "Hello there.", "Oh! Hello." })[1 + ZombRand(4)])
        s(({ "Finally! Do you know how cramped it is in there?", "Thanks for letting me out. I owe you one.",
             "I'm sticking with you, if that's okay.", "Where are we? ...Never mind. I'm with you." })[1 + ZombRand(4)])
    end
    local m = L.mode()
    -- one box, one person, no exceptions: extras are gone, and once someone's with you, so is any box
    do
        local items = friendItems(p)
        local allowed = (m == "surprise" and not (L.met() or md().usedSurprise)) and 1 or 0
        for i = allowed + 1, #items do
            local it = items[i]
            pcall(function() it:getContainer():DoRemoveItem(it) end)
            pcall(function() if it:getContainer() then it:getContainer():Remove(it) end end)
            warn(p, allowed == 0 and "It falls apart in your hands. One box, one person." or "One box, one person. The extra one fell apart.")
        end
        -- and your companion can't hold one either (picked up or given)
        if alive() then
            for _, it in ipairs(friendItems(Bridge.body)) do
                pcall(function() it:getContainer():DoRemoveItem(it) end)
                pcall(function() if it:getContainer() then it:getContainer():Remove(it) end end)
            end
        end
    end
    if m == "normal" or L.met() then return end
    local d = md()
    if m == "surprise" then
        if not d.opened and not (Bridge.leaveAt) and not L.leaving then holdBack() end
        return
    end
    -- story
    local hours = 0 pcall(function() hours = getGameTime():getWorldAgeHours() end)
    if not d.story then
        if not L.leaving and not Bridge.leaveAt then holdBack() end
        d.storyAt = d.storyAt or (hours + sv("FindDelayHours", 2))
        if hours >= d.storyAt then
            if d.newPerson then d.newPerson = nil L.newRandomPerson() end
            startStory(p)
        end
        return
    end
    local s = d.story
    -- hints: you hear them, and roughly which way
    local dist = math.sqrt((p:getX() - s.x) ^ 2 + (p:getY() - s.y) ^ 2)
    if not alive() and getTimestampMs() >= hintAt then
        hintAt = getTimestampMs() + 45000
        local what = ZombRand(2) == 0 and "crying" or "someone shouting for help"
        if ZombRand(3) == 0 then what = "fighting and screaming" end
        pcall(function()
            SWMHalo(p, "You hear " .. what .. " to the " .. direction(p, s.x, s.y))
        end)
        pcall(function() p:getEmitter():playSound(isMale() and "VoiceMaleSighSad" or "VoiceFemaleSighSad") end)
    end
    -- once they're there: sat crying, calling out when you get close
    if alive() then
        local b = Bridge.body
        if not (Bridge.pose and (Bridge.pose.anim == "Sit" or Bridge.pose.anim == "SitRubHands")) and dist > 3 then
            pcall(function() Bridge.setPose("SitRubHands", nil) end)
        end
        if dist < 10 and getTimestampMs() >= (s.cryAt or 0) then
            s.cryAt = getTimestampMs() + 15000
            sayL(CRY)
            s.cried = s.cried or getTimestampMs()
        end
        -- the scene plays out first: once you're right next to them and they've calmed a bit,
        -- they talk to you, and only then can you ask them to join
        if not s.sceneDone and s.cried and dist < 3.5 and getTimestampMs() - s.cried > 6000 then
            s.sceneDone = true
            pcall(function() Bridge.setPose(nil) end)
            pcall(function() b:faceLocationF(p:getX(), p:getY()) end)
            sayL({ "W-who are you? You're not... one of them?", "Okay... okay. You're real. Thank god.",
                   "I've been hiding here for days. Are you alone?" })
            s.askAt = getTimestampMs() + 5000
        end
        -- once it's safe (no zombies close), they ask if they can stay with you
        if s.sceneDone and s.askAt and getTimestampMs() >= s.askAt and not L.asking then
            local zeds = 0
            pcall(function()
                local list = getCell():getZombieList()
                for i = 0, list:size() - 1 do
                    local z = list:get(i)
                    if z ~= Bridge.body and z:isAlive() and (z:getX() - p:getX()) ^ 2 + (z:getY() - p:getY()) ^ 2 < 20 * 20 then zeds = zeds + 1 end
                end
            end)
            if zeds == 0 then
                s.askAt = nil
                L.askToStay(p)
            else
                s.askAt = getTimestampMs() + 5000
            end
        end
    end
end)

-- New game ("Join with you" / "Story find"):
--   Make them myself -> a quick "Man or woman?" pop-up, then the look editor.
--   Random           -> a brand-new random person.
-- (Their mod carries the last companion over to new games, so we always do this on a new character.)
local function respawnNow()
    local st = store()
    if st then st.outfitGiven, st.saved, st.items = nil, nil, nil end
    if alive() then
        pcall(function() Bridge.despawn() end)
        Bridge.genderRespawnAt = Bridge.time + 30
    end
end
L.respawnNow = respawnNow
L.editorAt = nil
Events.OnGameStart.Add(function()
    local d = md()
    if d.designed then return end
    local tries = 0
    local function try()
        tries = tries + 1
        local st, p = store(), getPlayer()
        if st and p and alive() and tries > 120 then
            Events.OnTick.Remove(try)
            local newChar = false pcall(function() newChar = p:getHoursSurvived() < 0.5 end)
            d.designed = true
            if not newChar or L.mode() == "surprise" then return end
            if sv("Who", 1) == 2 then
                pcall(function() L.newRandomPerson() end)
                respawnNow()
                L.askRel(p)
                log("new game: a random person")
                return
            end
            local function pickSex(g)
                local same = false pcall(function() same = BridgeData.genderOf(store()) == g end)
                if not same then
                    L.allowGender = true
                    pcall(function() Bridge.setGender(g) end)
                    L.allowGender = false
                end
                local due = getTimestampMs() + (same and 300 or 2500)
                L.askRel(p, function() L.editorAt = math.max(due, getTimestampMs() + 300) end)
            end
            local shown = dialog(p, "Who's coming with you?", "A man", "A woman",
                function() pickSex("male") end, function() pickSex("female") end)
            if not shown then L.editorAt = getTimestampMs() + 300 end
            log("new game: asked man or woman")
        elseif tries > 7200 then Events.OnTick.Remove(try) end
    end
    Events.OnTick.Add(try)
end)
-- open the look editor once they're (back) in the world
Events.OnTick.Add(function()
    if not L.editorAt or getTimestampMs() < L.editorAt then return end
    if not alive() then return end
    L.editorAt = nil
    local ok, err = pcall(function() BridgeAppearance.open() end)
    log(ok and "look editor opened" or ("look editor failed: " .. tostring(err)))
end)

-- they start with a baseball bat (not an axe: people would just take the axe)
local function starterBat()
    if BridgeData and BridgeData.STARTER_WEAPON then
        BridgeData.STARTER_WEAPON.female = "Base.BaseballBat"
        BridgeData.STARTER_WEAPON.male = "Base.BaseballBat"
    end
end
starterBat()
Events.OnGameBoot.Add(starterBat)
Events.OnGameStart.Add(starterBat)

-- their sex never changes once you've met them: for someone different, "Leave me alone"
L.allowGender = false
local function hookGender2()
    if not (Bridge and Bridge.setGender) or Bridge.SWMSexLocked then return Bridge ~= nil end
    Bridge.SWMSexLocked = true
    local base = Bridge.setGender
    Bridge.setGender = function(g, ...)
        if not L.allowGender and L.met() and alive() then
            SWMHalo(getPlayer(), "They can't change that. For someone new, pick \"Leave me alone\".")
            return "locked"
        end
        return base(g, ...)
    end
    return true
end
if not hookGender2() then Events.OnGameStart.Add(hookGender2) end

-- they never appear inside furniture (tables, beds, counters, chairs...)
local function clearSquare(sq)
    if not sq then return false end
    local free = false pcall(function() free = sq:isFree(false) end)
    if not free then return false end
    local ok = true
    pcall(function()
        local floor = sq:getFloor()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if o ~= floor then
                if o:getContainer() then ok = false return end
                local sp = o:getSprite()
                local p = sp and sp:getProperties()
                if p then
                    local has = p.has or p.Is
                    local function pv(k) local v = nil if p.get then v = p:get(k) elseif p.Val then v = p:Val(k) end if v == "" then v = nil end return v end
                    if pv("BedType") or pv("CustomName") then
                        local cn = (pv("CustomName") or ""):lower()
                        if pv("BedType") or cn:find("chair") or cn:find("sofa") or cn:find("table") or cn:find("counter")
                            or cn:find("desk") or cn:find("couch") or cn:find("bench") or cn:find("toilet") or cn:find("bath")
                            or cn:find("shower") or cn:find("sink") or cn:find("stove") or cn:find("fridge") then ok = false return end
                    end
                    if has and (has(p, "IsTable") or has(p, "IsTableTop") or has(p, "BlocksPlacement")) then ok = false return end
                end
            end
        end
    end)
    return ok
end
local function hookSpawnSpot()
    if not (Bridge and Bridge.spawnSpot) or Bridge.SWMClearSpawn then return Bridge ~= nil end
    Bridge.SWMClearSpawn = true
    local base = Bridge.spawnSpot
    Bridge.spawnSpot = function(cx, cy, z, ...)
        local x, y, zz = base(cx, cy, z, ...)
        local cell = getCell()
        if x and clearSquare(cell:getGridSquare(x, y, zz)) then return x, y, zz end
        local from = cell:getGridSquare(cx, cy, z)
        local room = from and from:getRoom()
        for r = 1, 5 do
            for dx = -r, r do
                for dy = -r, r do
                    if math.max(math.abs(dx), math.abs(dy)) == r then
                        local sq = cell:getGridSquare(cx + dx, cy + dy, z)
                        if sq and (room == nil or sq:getRoom() == room) and clearSquare(sq)
                            and not (from and from:isBlockedTo(sq) and r == 1) then
                            return cx + dx, cy + dy, z
                        end
                    end
                end
            end
        end
        return x, y, zz
    end
    return true
end
if not hookSpawnSpot() then Events.OnGameStart.Add(hookSpawnSpot) end

-- the look editor's "As I found him/her" list also offers the characters you saved
-- on the game's own character creation screen (men for a man, women for a woman)
local SKIN_RGB = { { 1, 0.91, 0.72 }, { 0.98, 0.79, 0.49 }, { 0.8, 0.65, 0.45 }, { 0.54, 0.38, 0.25 }, { 0.36, 0.25, 0.14 } }
local function savedCharacters()
    local out = {}
    local builds = nil
    pcall(function() builds = CharacterCreationMain.readSavedOutfitFile() end)
    if type(builds) ~= "table" then return out end
    for key, line in pairs(builds) do
        pcall(function()
            local f = {}
            for part in string.gmatch(line, "([^;]+)") do
                local k, v = part:match("^([^=]+)=(.*)$")
                if k then f[k] = v end
            end
            local male = f.gender == "2"
            local g = male and "male" or "female"
            -- nearest of the game's 5 skin tones -> body 1..5
            local sr, sg, sb = (f.skincolor or "1,1,1"):match("([%d%.]+),([%d%.]+),([%d%.]+)")
            sr, sg, sb = tonumber(sr) or 1, tonumber(sg) or 1, tonumber(sb) or 1
            local best, bd = 1, 1e9
            for i, c in ipairs(SKIN_RGB) do
                local d = (c[1] - sr) ^ 2 + (c[2] - sg) ^ 2 + (c[3] - sb) ^ 2
                if d < bd then best, bd = i, d end
            end
            local skins = BridgeData.skinsFor(g)
            local hair, hc = (f.hair or ""):match("^([^|]*)|?(.*)$")
            local hr, hg, hb = (hc or ""):match("([%d%.]+),([%d%.]+),([%d%.]+)")
            local first = (f.name or ""):match("^([^|]*)") or ""
            table.insert(out, {
                name = "Saved: " .. tostring(key),
                builtin = true,
                swmSaved = true,
                swmFirst = first,
                has = { skin = true, hair = hair ~= nil and hair ~= "", color = hr ~= nil, beard = male },
                raw = { skin = skins[best] or skins[1], hair = hair or "", color = (hr and (hr .. "," .. hg .. "," .. hb)) or "",
                        face = "", details = "", muscle = "", makeup = "", beard = f.beard or "", beardcolor = "" },
            })
        end)
    end
    return out
end
L.savedCharacters = savedCharacters
local function hookLooks()
    if not (BridgeLooks and BridgeLooks.find and BridgeAppearance and BridgeAppearance.Window) then return false end
    if BridgeLooks.SWMSaved then return true end
    BridgeLooks.SWMSaved = true
    local baseFind = BridgeLooks.find
    BridgeLooks.find = function(name, ...)
        if type(name) == "string" and name:sub(1, 7) == "Saved: " then
            for _, look in ipairs(savedCharacters()) do if look.name == name then return look end end
        end
        return baseFind(name, ...)
    end
    local baseRefresh = BridgeAppearance.Window.refreshLooks
    BridgeAppearance.Window.refreshLooks = function(self, ...)
        baseRefresh(self, ...)
        pcall(function()
            local want = BridgeData.genderOf(Bridge.store)
            local keep = self.lookCombo.selected
            self.fillingLooks = true
            for _, look in ipairs(savedCharacters()) do
                if BridgeLooks.genderOf(look) == want then self.lookCombo:addOption(look.name) end
            end
            self.lookCombo.selected = keep
            self.fillingLooks = false
        end)
    end
    return true
end
if not hookLooks() then Events.OnGameStart.Add(hookLooks) end

-- the look editor: "Close" says "Done", and Done keeps your changes
local function hookEditor()
    if not (BridgeAppearance and BridgeAppearance.Window and BridgeAppearance.Window.createChildren) then return false end
    if BridgeAppearance.Window.SWMDone then return true end
    BridgeAppearance.Window.SWMDone = true
    local base = BridgeAppearance.Window.createChildren
    BridgeAppearance.Window.createChildren = function(self, ...)
        base(self, ...)
        self.closeText = "Done"
        pcall(function() self.closeBtn:setTitle("Done") end)
    end
    -- picked one of your saved characters: they take that character's name too
    local baseApply = BridgeAppearance.Window.onApply
    BridgeAppearance.Window.onApply = function(self, ...)
        local r = baseApply(self, ...)
        pcall(function()
            local combo = self.lookCombo
            local name = combo and combo.options and combo.options[combo.selected]
            if type(name) == "string" and name:sub(1, 7) == "Saved: " then
                local who = name:sub(8)
                if who ~= "" and Bridge.setName then Bridge.setName(who) log("name set from saved character: " .. who) end
            end
        end)
        return r
    end
    local baseClose = BridgeAppearance.Window.onClose
    BridgeAppearance.Window.onClose = function(self, ...)
        pcall(function() self:onApply() end)
        return baseClose(self, ...)
    end
    return true
end
if not hookEditor() then Events.OnGameStart.Add(hookEditor) end

local function hookWindow()
    if not (BridgeWindow and BridgeWindow.toggle) or BridgeWindow.SWMLifeHooked then return BridgeWindow ~= nil end
    BridgeWindow.SWMLifeHooked = true
    local base = BridgeWindow.toggle
    BridgeWindow.toggle = function(...)
        if not L.met() then
            SWMHalo(getPlayer(), "Nobody's with you yet")
            return
        end
        return base(...)
    end
    return true
end
if not hookWindow() then Events.OnGameStart.Add(hookWindow) end

log("ready: meet mode = " .. L.mode())
