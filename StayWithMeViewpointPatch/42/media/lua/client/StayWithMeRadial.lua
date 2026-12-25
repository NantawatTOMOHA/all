--[[
    Stay With Me: Sim Life - her radial menu.
    The ` key (or the "Her radial menu" key) opens a wheel of her orders instead of a long drop-down list.
    Point at a slice and click. Groups (Home, Fight, Jobs) open their own wheel, with a Back slice.
    "More..." opens the full old menu (everything from both mods is still in there).
    Options > Mods > Sim Life - Radial menu: turn it off for the ` key, and open it at the mouse or the screen centre.
]]
require "ISUI/ISRadialMenu"

SWMRadial = SWMRadial or {}
local R = SWMRadial
local function log(m) print("[SWMRadial] " .. tostring(m)) end
local function C() return SWMChill or {} end
local function tex(name) local t = nil pcall(function() t = getTexture("media/ui/emotes/" .. name .. ".png") end) return t end
local function run(order) if SWMKeys and SWMKeys.run then SWMKeys.run(order) end end

-- ------------------------------------------------------------- options
R.useForKey = true
R.atMouse = true
pcall(function()
    if not (PZAPI and PZAPI.ModOptions) then return end
    local opt = PZAPI.ModOptions:create("StayWithMeRadial", "Sim Life - Radial menu")
    if opt.addTickBox then
        R.keyOpt = opt:addTickBox("radialKey", "Use the radial menu for the ` key", true,
            "Ticked: the ` key opens her wheel of orders. Untick for the old drop-down list.")
    end
    if opt.addComboBox then
        R.posOpt = opt:addComboBox("radialAt", "Open the wheel at", "Where her wheel opens on your screen.")
        R.posOpt:addItem("The mouse", true)
        R.posOpt:addItem("The middle of the screen", false)
    end
end)
function R.enabledForKey()
    local v = true
    if R.keyOpt and R.keyOpt.getValue then pcall(function() v = R.keyOpt:getValue() end) end
    return v ~= false
end
local function openAtMouse()
    local v = 1
    if R.posOpt and R.posOpt.getValue then pcall(function() v = R.posOpt:getValue() end) end
    return tonumber(v) ~= 2
end

-- ------------------------------------------------------------- the wheels
local function icon(name) local t = nil pcall(function() t = getTexture("media/textures/SWMRadial/" .. name .. ".png") end) return t or tex("shrug") end
local function call(f, ...) local a = { ... } return function() pcall(function() f(unpack(a)) end) end end
local function pnum() local p = getPlayer() return p and p:getPlayerNum() or 0 end

local function moreMenu()
    local p = getPlayer() if not p then return end
    pcall(function()
        local ctx = ISContextMenu.get(p:getPlayerNum(), getMouseX(), getMouseY())
        local title = ctx:addOption(Bridge.companionName and Bridge.companionName() or "Companion")
        title.notAvailable = true
        BridgeMenu.fill(ctx, p:getPlayerNum())
        ctx:setVisible(true)
    end)
end

-- our home options (bed, room, moving, keep it down...) come from the same list as the old menu
local function ours(prefix)
    local list = {}
    if SWMChill and SWMChill.collectMenu then list = SWMChill.collectMenu() end
    for _, e in ipairs(list) do
        if string.sub(e.text, 1, #prefix) == prefix then return e end
    end
    return nil
end
local function addOurs(m, prefix, texture)
    local e = ours(prefix) if not e then return false end
    m:addSlice(e.text, texture, function() pcall(function() e.fn(e.target, unpack(e.args)) end) end)
    return true
end

-- the small "How to" button in the middle of the wheel, under the text
local function dropHowTo()
    if R.howBtn then pcall(function() R.howBtn:removeFromUIManager() end) R.howBtn = nil end
end
local function menuOpen(menu)
    local open, ok = false, pcall(function() open = UIManager.getUI():contains(menu.javaObject) end)
    if not ok then pcall(function() open = menu:isReallyVisible() end) end
    return open
end
local function addHowTo(menu)
    dropHowTo()
    pcall(function()
        -- its own little window on top of the wheel (the wheel itself doesn't draw buttons)
        local w, h = 80, 24
        local x = menu:getX() + menu:getWidth() / 2 - w / 2
        local y = menu:getY() + menu:getHeight() / 2 + 24
        local b = ISButton:new(x, y, w, h, "How to", nil, function()
            pcall(function() menu:undisplay() end)
            dropHowTo()
            if SWMGuide and SWMGuide.open then SWMGuide.open() end
        end)
        b:initialise() b:instantiate()
        b:setImage(icon("help")) b.forcedWidthImage = 16 b.forcedHeightImage = 16
        b.borderColor = { r = 1, g = 1, b = 1, a = 0.5 }
        b.backgroundColor = { r = 0, g = 0, b = 0, a = 0.75 }
        b:setAlwaysOnTop(true)
        b:addToUIManager()
        R.howBtn, R.howFor, R.howSlices = b, menu, menu.slices
    end)
end
-- the wheel closed (or the game reused it for the car / guns): the button goes too
Events.OnTick.Add(function()
    local b, m = R.howBtn, R.howFor
    if not b then return end
    if not m or not menuOpen(m) or m.slices ~= R.howSlices then dropHowTo() end
end)

-- a sub-wheel or the full list opens only once you let go of the mouse (and a moment after),
-- so the same click doesn't also pick something in the next menu
local function later(fn, arg) R.pending = { fn = fn, arg = arg, at = getTimestampMs() + 200 } end
Events.OnTick.Add(function()
    local q = R.pending
    if not q or getTimestampMs() < q.at then return end
    local down = false pcall(function() down = isMouseButtonDown(0) or isMouseButtonDown(1) end)
    if down then q.at = getTimestampMs() + 100 return end
    R.pending = nil
    pcall(q.fn, q.arg)
end)

local WHEELS = {}
local function show(name)
    local p = getPlayer() if not p then return end
    local build = WHEELS[name] if not build then return end
    local menu = getPlayerRadialMenu(p:getPlayerNum())
    pcall(function() local ctx = getPlayerContextMenu(p:getPlayerNum()) if ctx and ctx:isVisible() then ctx:closeAll() end end)
    menu:clear()
    build(menu)
    if openAtMouse() then
        local x, y = getMouseX(), getMouseY()
        menu:setX(x - menu:getWidth() / 2)
        menu:setY(y - menu:getHeight() / 2)
    else
        menu:center()
    end
    menu:addToUIManager()
    addHowTo(menu)
    if JoypadState and JoypadState.players and JoypadState.players[p:getPlayerNum() + 1] then
        pcall(function() menu:setHideWhenButtonReleased(Joypad.DPadUp) setJoypadFocus(p:getPlayerNum(), menu) end)
    end
    R.lastWheel = name
end
R.show = show
R.showName = show

WHEELS.main = function(m)
    m:addSlice("Come with me", icon("follow"), run, "follow")
    m:addSlice("Wait here", icon("wait"), run, "wait")
    m:addSlice("Home & RV...", icon("house"), later, R.showName, "home")
    m:addSlice("Fight...", icon("fist"), later, R.showName, "fight")
    m:addSlice("Jobs...", icon("briefcase"), later, R.showName, "jobs")
    if BridgeSocial and BridgeSocial.ACTIONS then m:addSlice("Talk...", icon("talk"), later, R.showName, "talk") end
    if BridgeMenu and BridgeMenu.onEquip then m:addSlice("Equipment", icon("backpack"), call(function() BridgeMenu.onEquip(pnum()) end)) end
    m:addSlice("Treat my wounds", icon("firstaid"), run, "heal")
    m:addSlice("More...", icon("more"), later, moreMenu)
end
-- a greyed-out slice: shown so you know it's there, says why it can't be done yet
local function greyed(m, text, texture, why)
    m:addSlice(text, texture, function() pcall(function() getPlayer():setHaloNote(why, 255, 90, 90, 300) end) end)
end
local function rv() return SWMRV or {} end

WHEELS.home = function(m)
    local c = C()
    m:addSlice("Back", icon("back"), later, R.showName, "main")
    pcall(function() SWMRV.showHome(10) end)   -- her home lights up on the floor you're on
    -- go chill: always here (already chilling = she picks something new to do)
    local e = ours("We're home, go chill")
    if not e then local g = ours("Go chill") if g and g.text == "Go chill" then e = g end end
    if e then
        m:addSlice("Go chill", icon("chill"), function() pcall(function() e.fn(e.target, unpack(e.args)) end) end)
    elseif c.on then
        m:addSlice("Go chill", icon("chill"), call(function()
            pcall(c.endActivity)
            if c.say then c.say(({ "Okay, okay. Chilling.", "Feet up it is.", "Fine by me." })[1 + ZombRand(3)]) end
        end))
    end
    -- the house
    addOurs(m, "This is home", icon("home_set"))
    -- the RV: set it in the RV; greyed until you're in one
    if not addOurs(m, "This is our RV", icon("rv")) and not (rv().rvSet and rv().rvSet()) then
        greyed(m, "This is our RV (get in the RV first)", icon("rv_off"), "Get in the RV first")
    end
    -- beds (house or RV, wherever you are)
    addOurs(m, "This is our bed", icon("bed"))
    addOurs(m, "This is your bed", icon("bed"))
    addOurs(m, "This is your room", icon("room"))
    if not c.inRV and rv().rvSet and rv().rvSet() and not (rv().rvBedSet and rv().rvBedSet()) then
        greyed(m, "RV bed (set it in the RV)", icon("bed_off"), "Set her RV bed inside the RV")
    end
    -- forget a home
    local mv = ours("Come on, we're moving home")
    if mv then
        m:addSlice(c.inRV and "Forget the RV" or "Come on, we're moving home", c.inRV and icon("rv_forget") or icon("moving"),
            function() pcall(function() mv.fn(mv.target, unpack(mv.args)) end) end)
    end
    if not c.inRV and rv().rvSet and rv().rvSet() then
        m:addSlice("Forget the RV", icon("rv_forget"), call(function() SWMRV.forgetRV() end))
    end
    addOurs(m, "Leave me alone", icon("bye"))
    m:addSlice("Settings...", icon("cog"), later, R.showName, "settings")
end
WHEELS.settings = function(m)
    m:addSlice("Back", icon("back"), later, R.showName, "home")
    m:addSlice("Stand up (unstick)", icon("standup"), run, "unstick")
    m:addSlice("Reload their look (fresh body next to you)", icon("recycle"), call(function() SWMChill.reloadLook() end))
    local c = C()
    local always = c.where and not c.whereAuto
    m:addSlice(always and "Arrow always on: ON" or "Arrow always on: OFF", icon("arrow"),
        call(function() SWMChill.setWhere(not always) end))
    addOurs(m, "Keep it down", icon("mute"))
end
WHEELS.fight = function(m)
    m:addSlice("Back", icon("back"), later, R.showName, "main")
    m:addSlice("Go get them", icon("sword"), run, "attack")
    m:addSlice("Back me up", icon("backup"), run, "backup")
    m:addSlice("Bodyguard", icon("guard"), run, "guard")
    m:addSlice("Stay behind me", icon("behind"), run, "behind")
    m:addSlice("Back off, I got this", icon("backoff"), run, "backoff")
    -- her gun (Stay With Me 0.5): one slice shows the OTHER weapon, so you can always flip
    local G = SWMGuns
    if G then
        -- the slice shows what she's using NOW (icon + name); clicking swaps to the other one
        if not G.hasGun() then
            greyed(m, "Using: " .. G.meleeName() .. "  (give them a gun to swap)", icon("axe"), "Give them a gun first (right-click a gun > Equip primary firearm)")
        elseif G.usingGun() then
            m:addSlice("Using: " .. G.gunName() .. "  (click: " .. G.meleeName() .. ")", icon("gun"), call(function() G.setGun(false) end))
        else
            m:addSlice("Using: " .. G.meleeName() .. "  (click: " .. G.gunName() .. ")", icon("axe"), call(function() G.setGun(true) end))
        end
        if G.hasGun() then
            local nr = G.nextRate()
            m:addSlice("Fire rate: " .. G.RATE_NAMES[G.rate()] .. "  (click: " .. G.RATE_NAMES[nr] .. ")", icon("rate_" .. G.rate()),
                call(function() G.setRate(nr) end))
            local na = G.nextAmmo()
            m:addSlice("Ammo: " .. G.AMMO_NAMES[G.ammo()] .. "  (click: " .. G.AMMO_NAMES[na] .. ")", icon("ammo_" .. G.ammo()),
                call(function() G.setAmmo(na) end))
        end
    end
end
-- in the car: just what makes sense while you drive
WHEELS.car = function(m)
    addOurs(m, "Fill trunk", icon("trunk_in"))
    if not ours("Fill trunk") then
        m:addSlice("Fill trunk", icon("trunk_in"), call(function() if SWMBatch and SWMBatch.trunk then SWMBatch.trunk() end end))
    end
    if BridgeSocial and BridgeSocial.ACTIONS then
        m:addSlice("Talk...", icon("talk"), later, function() R.talkBack = "car" R.showName("talk") end)
    end
end
function R.openCar()
    R.talkBack = "car"
    local ok, err = pcall(show, "car")
    if not ok then log("car wheel failed: " .. tostring(err)) end
    return ok
end
WHEELS.jobs = function(m)
    m:addSlice("Back", icon("back"), later, R.showName, "main")
    m:addSlice("Loot the area", icon("lootbag"), run, "loot")
    m:addSlice("Move the bodies", icon("drag"), call(function() BridgeMenu.onJobMoveCorpses() end))
    m:addSlice("Chop trees", icon("axe"), call(function() BridgeMenu.onJobChopTree() end))
    m:addSlice("Clean up", icon("sponge"), call(function() BridgeMenu.onJobCleanUp() end))
    m:addSlice("Clear plants", icon("wateringcan"), call(function() BridgeMenu.onJobClearPlants() end))
    m:addSlice("Wash yourself", icon("shower"), call(function() BridgeMenu.onWash() end))
    m:addSlice("Exercise", icon("exercise"), run, "exercise")
    addOurs(m, "Fill trunk", icon("trunk_in"))
    addOurs(m, "Unload trunk", icon("trunk_out"))
    m:addSlice("Cancel the job", icon("cancel"), call(function() BridgeMenu.onCancelTask() end))
end
local TALK_ICONS = { chat = "t_chat", joke = "t_joke", compliment = "t_compliment", thanks = "t_thanks",
    comfort = "t_comfort", flirt = "t_flirt", hug = "t_hug", kiss = "t_kiss", story = "t_story", music = "t_music",
    food = "t_food", love = "t_love", ask = "t_ask" }
local function talkIcon(a, off)
    local id = string.lower(tostring(a.id))
    local sfx = off and "_off" or ""
    for k, v in pairs(TALK_ICONS) do if string.find(id, k, 1, true) then return icon(v .. sfx) end end
    return icon((a.romantic and "t_love" or "t_chat") .. sfx)
end
-- their Talk choices, same rules as their menu (greyed ones are left out)
WHEELS.talk = function(m)
    m:addSlice("Back", icon("back"), later, R.showName, R.talkBack or "main")
    addOurs(m, "How many kills", icon("kills"))
    local r = BridgeData.relOf(Bridge.store) if not r then return end
    local tr = function(k) local t = k pcall(function() t = BridgeData.text(k) end) return t end
    local calm, busy = true, false
    pcall(function() calm = BridgeSocial.relaxed(r) end)
    local romanceOn = true pcall(function() romanceOn = BridgeSocial.romanceOn() ~= false end)
    local n = 0
    for _, a in ipairs(BridgeSocial.ACTIONS) do
        if n >= 13 then break end
        if not (a.romantic and not romanceOn) then   -- romance turned off in settings: not shown at all
            local open, reason = false, nil
            pcall(function() open = a.gate(r) end)
            if open then pcall(function() reason = BridgeSocial.talkBlock(a.id, r, calm, busy) end) end
            local name = tr("Talk_" .. a.id)
            n = n + 1
            if open and reason == nil then
                m:addSlice(name, talkIcon(a), call(function() BridgeSocial.talk(a.id) end))
            elseif open then
                local why = tr("TalkCant" .. tostring(reason))
                greyed(m, name .. " (" .. why .. ")", talkIcon(a, true), why)
            else
                greyed(m, name .. " (not yet)", talkIcon(a, true), "You're not close enough for that yet")
            end
        end
    end
    if r.f and r.f >= 20 then m:addSlice(tr("Talk_Ask"), icon("t_ask"), call(function() BridgeSocial.ask() end))
    else greyed(m, tr("Talk_Ask") .. " (not yet)", icon("t_ask_off"), "You're not close enough for that yet") end
end

function R.open()
    if not (Bridge and Bridge.alive and Bridge.alive()) then return end
    R.talkBack = "main"
    local ok, err = pcall(show, "main")
    if not ok then log("open failed: " .. tostring(err)) moreMenu() end
end

log("ready")
