--[[
    Stay With Me - keys for her orders + a "how she works" pop-up.
    Keys are set in Options > Mods. None are bound by default: players pick their own. Orders only work when she can
    hear you (talking range). "Where are u" works from anywhere: it only shows the arrow.
]]
SWMKeys = SWMKeys or {}
local K = SWMKeys
local TAG = "[SWMKeys] "
local function log(m) print(TAG .. tostring(m)) end

-- id, label, default key (numpad), what it does, needs her close?
local ORDERS = {
    { "follow",  "Come with me",        0,  "near" },
    { "wait",    "Wait here",           0,  "near" },
    { "chill",   "We're home, go chill / Come with me", 0, "near" },
    { "backup",  "Back me up",          0,  "near" },
    { "attack",  "Go get them",         0,  "near" },
    { "guard",   "Bodyguard",           0,  "near" },
    { "loot",    "Loot the area (their job)", 0, "near" },
    { "behind",  "Stay behind me",      0,  "near" },
    { "exercise","Exercise",            0,  "near" },
    { "trunk",   "Fill trunk",          0,  "any"  },   -- works from the driver's seat too
    { "heal",    "Treat my wounds",     0,  "near" },
    { "smoke",   "Come smoke with me",  0,  "near" },
    { "where",   "Where are u (arrow)", 0,  "any"  },
    { "backoff", "Back off, I got this", 0, "near" },
    { "unstick", "Stand up (unstick)",  0,  "near" },
    { "radial",  "Companion radial menu",     0,  "any"  },
    { "reload",  "Reload their look (missing head / body)", 0, "any" },
}
K.binds = {}

local function loadOptions()
    if not (PZAPI and PZAPI.ModOptions) then log("no mod options in this game version, using numpad defaults") return end
    local ok, err = pcall(function()
        local opt = PZAPI.ModOptions:create("StayWithMeKeys", "Stay With Me - Her Keys")
        -- the talk key: menu when they're close, arrow when they're far (` to start with)
        if opt.addKeyBind then
            K.talkBind = opt:addKeyBind("talk", "Talk to them / Where are they", 41,
                "Close by: opens their menu. Far away: shows the arrow to them.")
        end
        for _, o in ipairs(ORDERS) do
            if opt.addKeyBind then
                K.binds[o[1]] = opt:addKeyBind(o[1], o[2], o[3], "Press to tell them: " .. o[2])
            end
        end
    end)
    if not ok then log("couldn't add key options: " .. tostring(err)) end
end
loadOptions()

function K.talkKey()
    local k = nil
    if K.talkBind and K.talkBind.getValue then pcall(function() k = K.talkBind:getValue() end) end
    return k or 41
end

local function keyFor(id, default)
    local b = K.binds[id]
    local k = nil
    if b and b.getValue then pcall(function() k = b:getValue() end) end
    return k or default
end

local function herClose()
    local ok = false
    pcall(function() ok = BridgeMenu.inTalkRange() end)
    if not ok then
        -- fallback: within 15 tiles, same floor
        local p, b = getPlayer(), Bridge and Bridge.body
        if p and b then
            local dx, dy = p:getX() - b:getX(), p:getY() - b:getY()
            ok = dx * dx + dy * dy < 15 * 15 and math.abs(p:getZ() - b:getZ()) < 1
        end
    end
    return ok
end

local C = SWMChill or {}
local DO = {
    follow  = function() if SWMWaitHold then SWMWaitHold.on = false end if SWMFight and SWMFight.cancelBoost then SWMFight.cancelBoost() end if C.on then C.stop(false) else BridgeMenu.onFollow() end end,
    wait    = function() if C.on then C.stop(true) end BridgeMenu.onWait() end,
    chill   = function()
        if C.on then   -- already home: asking again doesn't send them off with you
            pcall(function() if C.say then C.say(({ "I'm already home, silly.", "Yep, I'm chilling.", "Already on it." })[1 + ZombRand(3)]) end end)
            return
        end
        C.buddy = false
        if C.home and C.atHome and not C.atHome() then
            pcall(function() SWMHalo(getPlayer(), "You're not at home") end)
            return
        end
        C.start(false)
        if C.home then C.cx, C.cy, C.cz = C.home[1], C.home[2], C.home[3]
        else C.home = { C.cx, C.cy, C.cz } pcall(function() getPlayer():getModData().SWMHome = { C.cx, C.cy, C.cz } end) end
    end,
    backup  = function() BridgeMenu.onCombat("backup") end,
    attack  = function() BridgeMenu.onCombat("aggressive") end,
    guard   = function() BridgeMenu.onCombat("bodyguard") end,
    -- you want the kills: they stay out of the fight (still defend themselves if grabbed)
    backoff = function() if SWMFight and SWMFight.cancelBoost then SWMFight.cancelBoost() end BridgeMenu.onCombat("stayback") end,
    loot    = function()
        if SWMBatch and SWMBatch.job and SWMBatch.job.kind == "sweep" then
            pcall(function() C.say("Already on it!") end) return
        end
        BridgeMenu.onJobLootArea()   -- their own loot job now (she can head off and come back)
    end,
    trunk   = function()
        if SWMBatch and SWMBatch.job and SWMBatch.job.kind == "trunk" then
            pcall(function() C.say("Already on it!") end) return
        end
        if SWMBatch and SWMBatch.trunk then SWMBatch.trunk() end
    end,
    heal    = function() BridgeMenu.onHeal() end,
    behind  = function() if BridgeMenu.onKeepSide then BridgeMenu.onKeepSide("behind") end end,
    exercise= function() if BridgeMenu.onExercise then BridgeMenu.onExercise() end end,
    radial  = function() if SWMRadial and SWMRadial.open then SWMRadial.open() end end,
    smoke   = function() C.comeSmoke() end,
    where   = function() if C.where then C.setWhere(false) else C.seek() end end,
    dismiss = function() if SWMLife and SWMLife.dismiss then SWMLife.dismiss() end end,
    unstick = function() C.standTimes = nil C.forceStand() end,
    reload  = function() if C.reloadLook then C.reloadLook() end end,
}

local SAY = {
    follow = "Come with me!", wait = "Wait here.", chill = "Go chill, we're home.", backup = "Back me up!", backoff = "Back off, I got this.",
    attack = "Go get them!", guard = "Stay close, guard me.", loot = "Clear this floor.", trunk = "Fill the trunk.",
    heal = "Can you patch me up?", behind = "Stay behind me.", exercise = "Let's work out.", smoke = "Come smoke with me.", unstick = "Get up, you're stuck.",
}
Events.OnKeyPressed.Add(function(key)
    local p = getPlayer()
    if not p or p:isDead() then return end
    if not (Bridge and Bridge.alive) then return end
    if SWMLife and SWMLife.met and not SWMLife.met() then return end   -- not joined you yet
    for _, o in ipairs(ORDERS) do
        local k = keyFor(o[1], o[3])
        if k and k ~= 0 and key == k then
            -- pressed twice by accident: the second press is ignored
            local nowMs = getTimestampMs()
            K.lastPress = K.lastPress or {}
            if nowMs - (K.lastPress[o[1]] or 0) < 1500 then return end
            -- spamming different orders: one order per second, the rest are ignored (no breaking her)
            if nowMs - (K.anyPress or 0) < 1000 then return end
            K.lastPress[o[1]] = nowMs
            K.anyPress = nowMs
            if o[4] == "near" and not herClose() then
                -- too far to hear you: no orders from across town
                pcall(function() SWMHalo(p, "They can't hear you from here") end)
                return
            end
            -- you say it out loud (over your head), like a real order
            local said = SAY[o[1]]
            if o[1] == "follow" and C.on then said = "Come on, with me." end
            if said then if SWMPlayerSay then SWMPlayerSay(p, said) else pcall(function() p:Say(said) end) end end
            local ok, err = pcall(DO[o[1]])
            if not ok then log("order " .. o[1] .. " failed: " .. tostring(err)) end
            return
        end
    end
end)

-- the same orders, run from somewhere else (her radial menu): you say it, she does it
function K.run(name)
    local p = getPlayer()
    if not p or not DO[name] then return end
    for _, o in ipairs(ORDERS) do
        if o[1] == name and o[4] == "near" and not herClose() then
            pcall(function() SWMHalo(p, "They can't hear you from here") end)
            return
        end
    end
    local said = SAY[name]
    if name == "follow" and C.on then said = "Come on, with me." end
    if said then if SWMPlayerSay then SWMPlayerSay(p, said) else pcall(function() p:Say(said) end) end end
    local ok, err = pcall(DO[name])
    if not ok then log("order " .. name .. " failed: " .. tostring(err)) end
end

-- ------------------------------------------------------------------ help pop-up
local function keyName(k)
    local n = nil
    pcall(function() n = Keyboard.getKeyName(k) end)
    return n or tostring(k)
end
function K.helpText()
    local lines = {
        " <H1> How she works <LINE> <LINE> ",
        " <SIZE:medium> Talk to her: <LINE> ",
        " - Look at her and press the ` key (under Esc), or right-click her. <LINE> ",
        " - If she's far away, the ` key just shows a white arrow to where she was last. <LINE> <LINE> ",
        " Quick keys (change them in Options > Mods): <LINE> ",
    }
    for _, o in ipairs(ORDERS) do
        table.insert(lines, " - " .. keyName(keyFor(o[1], o[3])) .. " : " .. o[2] .. " <LINE> ")
    end
    table.insert(lines, " <LINE> Orders only work when she can hear you. <LINE> ")
    table.insert(lines, " <LINE> Go chill: she lives at your base, cooks, cleans, showers, sleeps and reacts to what you do. <LINE> ")
    return table.concat(lines)
end
function K.showHelp()
    local w, h = 520, 520
    local x = getCore():getScreenWidth() / 2 - w / 2
    local y = getCore():getScreenHeight() / 2 - h / 2
    local ok, err = pcall(function()
        local m = ISModalRichText:new(x, y, w, h, K.helpText(), false)
        m:initialise()
        m:addToUIManager()
    end)
    if not ok then log("help pop-up failed: " .. tostring(err)) end
end

log("ready: her orders can be bound to keys in Options > Mods (none bound by default)")
