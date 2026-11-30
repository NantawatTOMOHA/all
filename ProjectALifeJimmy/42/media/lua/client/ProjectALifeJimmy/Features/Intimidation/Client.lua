-- Intimidation (client): tap the shout key (Q) while aiming a gun at an A-Life NPC (within
-- 12 tiles, in front of you, in sight). What you shout follows where things stand:
--   not given up yet     "Hands up!"            the server rolls (Server.lua)
--   given up to you      "Drop your weapon!"    they drop it
--   disarmed             "Empty your pockets!"  they turn them out
--   after that           "Stay down!"           (letting them go is in the right-click menu)
-- A step needs 2.5 s since the last one; tapping faster just gets "Now!". Your shout keeps
-- the game's animation, voice and noise (zombies hear it); only the words are ours. Aiming at
-- nobody, Q is the game's own shout. Someone who surrendered to you: right-click next to them >
-- [A-Life Jimmy] > drop your weapon / empty your pockets / let them go.
-- On A-Life 1.4 (I.mode): by default the same words give A-Life's own talk orders instead ("holdup14", the server's
-- Holdups14.lua: hands up, then its weapons frisk, then its pockets frisk; let them go with its "Lower your hands" in
-- the talk window, or walk off). A hands up they give in to opens its talk window with them on the Orders tab
-- (C.openTalk); Q while that window is open is the hands up again. In "talk" mode Q is the game's shout; in "ours" mode
-- it's all as above.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/Intimidation/Intimidation"
local J = ProjectALifeJimmy
local I = J.Intimidation

require "ISUI/ISEmoteRadialMenu"

local C = { reach = 12, cone = 0.9, tapMs = 450, pressedAtMs = nil, radius = 2, captives = {}, done = {},
    stepGapMs = 2500, lastStepMs = {}, shoutRadius = 30,
    -- What the player shouts (Translate/EN: IGUI_ALJ_HoldupShout_*_1..n), read when shouted.
    lineKeys = { demand = "IGUI_ALJ_HoldupShout_Demand", disarm = "IGUI_ALJ_HoldupShout_Disarm", pockets = "IGUI_ALJ_HoldupShout_Pockets",
        stay = "IGUI_ALJ_HoldupShout_Stay", hurry = "IGUI_ALJ_HoldupShout_Hurry" } }
C.lines = setmetatable({}, { __index = function(_, k) local key = C.lineKeys[k] return key and J.lines(key) or nil end })
I.client = C

local function send(player, command, args)
    if J.isMultiplayerClient() then
        sendClientCommand(player, J.MODULE, command, args)
    elseif J.commands[command] then
        J.commands[command](player, args)
    end
end

-- Aiming a firearm?
function C.aimingGun(player)
    local _, aiming = J.call(player, "isAiming")
    local _, weapon = J.call(player, "getPrimaryHandItem")
    local _, firearm = J.call(weapon, "isAimedFirearm")
    return aiming == true and firearm == true
end

-- The A-Life NPC in front of the player (nearest in the aim cone, in sight), or nil.
function C.target(player)
    local okCell, cell = pcall(getCell)
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    local _, dir = J.call(player, "getForwardDirection")
    local _, fx = J.call(dir, "getX")
    local _, fy = J.call(dir, "getY")
    if not (tonumber(px) and tonumber(fx)) then return nil end
    local best, bestD
    for i = 0, (tonumber(size) or 0) - 1 do
        local z = list:get(i)
        local _, data = J.call(z, "getModData")
        local uid = type(data) == "table" and data.ProjectALifeUID or nil
        local _, dead = J.call(z, "isDead")
        local _, zz = J.call(z, "getZ")
        if type(uid) == "string" and dead ~= true and math.floor(tonumber(zz) or 0) == math.floor(tonumber(pz) or 0) then
            local _, x = J.call(z, "getX")
            local _, y = J.call(z, "getY")
            local dx, dy = (x or 0) - px, (y or 0) - py
            local d = math.sqrt(dx * dx + dy * dy)
            if d > 0.5 and d <= C.reach and (dx * fx + dy * fy) / d >= C.cone then
                local _, seen = J.call(player, "CanSee", z)
                if seen ~= false and (bestD == nil or d < bestD) then best, bestD = uid, d end
            end
        end
    end
    return best
end

-- Where things stand with this NPC: "demand", "disarm", "pockets" or "stay".
function C.stepFor(player, uid)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and type(actors.read) == "function" and actors.read(uid) or nil
    local m = record and type(record.memory) == "table" and record.memory or {}
    local key = J.playerKey(player)
    local captive = (C.captives[uid] or 0) > J.nowMs() or I.heldBy(m, key)
    if not captive then return "demand" end
    local done = C.done[uid] or {}
    if not (done.disarm or m.jimmyDisarmed == true) then return "disarm" end
    if not (done.pockets or m.jimmyRobbed == true) then return "pockets" end
    return "stay"
end

-- The same on A-Life 1.4, held by its own surrender: the server's word (I.held14, I.done14) or what A-Life's memory
-- shows here (memory.orderedTo; jimmyDisarmed once its disarm took a weapon).
function C.stepFor14(player, uid)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and type(actors.read) == "function" and actors.read(uid) or nil
    local m = record and type(record.memory) == "table" and record.memory or {}
    local key = J.playerKey(player)
    local captive = (I.held14[uid] or 0) > J.nowMs() or I.alifeHeldBy(m, key)
    if not captive then return "demand" end
    local done = I.done14[uid] or {}
    if not done.disarm then return "disarm" end
    if not done.pockets then return "pockets" end
    return "stay"
end

-- ---------------------------------------------------------------- 1.4: its talk window after a hands up
-- A Q hands up they give in to (the server's held reply with fresh: they weren't held before) opens A-Life's own
-- conversation with them, on its Orders tab, for what comes next (drop it, pockets, get out, lower your hands). Only
-- for a hands up this Q asked for a moment ago, and only where A-Life would open one itself (its canTalk: alive and
-- talkable; on your floor within its 6 tiles, or its order range). Refused or a fight: no held reply, no window.
C.talk = { askMs = 5000, reach = 6, group = "Orders", asked = {}, queue = {} }

local function talkMenu()
    local menu = ProjectALife and ProjectALife.TalkMenu
    return type(menu) == "table" and type(menu.open) == "function" and menu or nil
end

-- A-Life's talk window open with this NPC now?
function C.talking(uid)
    local menu = talkMenu()
    local panel = menu and menu.instance
    if type(panel) ~= "table" or uid == nil or tostring(panel.uid) ~= tostring(uid) then return false end
    local _, visible = J.call(panel, "isVisible")
    return visible == true
end

-- What Q says on 1.4 and whether it asks for the window: with its window open on them, the hands up again (its "hands
-- stay up"), no second window; otherwise the next step, and a hands up asks for the window.
function C.step14(player, uid)
    if C.talking(uid) then return "demand", false end
    local step = C.stepFor14(player, uid)
    return step, step == "demand"
end

-- The server's held reply (I.note14 -> I.onHeld14): they gave in to this player's hands up; the window opens next tick.
function C.onHeld14(uid, info)
    local asked = C.talk.asked[uid]
    C.talk.asked[uid] = nil
    if type(asked) ~= "table" or J.nowMs() > asked.untilMs then return false end
    C.talk.queue[#C.talk.queue + 1] = { uid = uid, player = asked.player }
    return true
end
I.onHeld14 = C.onHeld14

-- Open it? true, or false and why not.
function C.talkDecision(player, uid)
    if not J.enabled("intimidation") or I.mode() ~= "alife" then return false, "off" end
    local menu = talkMenu()
    if menu == nil then return false, "no_window" end
    if C.talking(uid) then return false, "open" end
    if (I.held14[uid] or 0) <= J.nowMs() then return false, "not_held" end
    local _, dead = J.call(player, "isDead")
    if player == nil or dead == true then return false, "dead" end
    local speech = ProjectALife.Speech
    local shell = speech ~= nil and type(speech.findShell) == "function" and speech.findShell(uid) or nil
    local record = type(menu.recordFor) == "function" and menu.recordFor(uid) or nil
    if shell == nil or type(record) ~= "table" then return false, "gone" end
    if type(menu.canTalk) == "function" and menu.canTalk(shell, record) ~= true then return false, "cant_talk" end
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    if not (tonumber(px) and tonumber(sx)) then return false, "gone" end
    local near = math.floor(tonumber(pz) or 0) == math.floor(tonumber(sz) or 0)
        and (sx - px) ^ 2 + ((tonumber(sy) or 0) - (tonumber(py) or 0)) ^ 2 <= C.talk.reach * C.talk.reach
    if not near and not (speech ~= nil and type(speech.orderOkFor) == "function" and speech.orderOkFor(uid, player, shell, J.nowMs()) == true) then
        return false, "too_far"
    end
    return true, nil, shell, record
end

-- Its window on the Orders tab (both windows' tabs carry .topic and pick with selectTopic; the cursor to the top for a
-- joypad).
function C.toOrders(panel)
    for _, tab in ipairs(type(panel) == "table" and type(panel.tabs) == "table" and panel.tabs or {}) do
        if type(tab) == "table" and tab.topic == C.talk.group then
            panel.cursor = 1
            J.call(panel, "selectTopic", tab)
            J.call(panel, "clampCursor")
            return true
        end
    end
    return false
end

-- Open its conversation with them (its own Menu.open: Classic or Cinematic, its joypad focus) on the Orders tab.
function C.openTalk(player, uid)
    local ok, why, shell, record = C.talkDecision(player, uid)
    if not ok then return false, why end
    local menu = talkMenu()
    local speech = ProjectALife.Speech
    local key = speech ~= nil and type(speech.playerKey) == "function" and speech.playerKey(player) or nil
    local name, faction, role, known
    if type(menu.describe) == "function" then
        local okD, _, n, f, r, k = pcall(menu.describe, record, key, 1)
        if okD then name, faction, role, known = n, f, r, k end
    end
    local _, num = J.call(player, "getPlayerNum")
    pcall(menu.open, tonumber(num) or 0, uid, shell, name, faction, role, known)
    if not C.talking(uid) then return false, "not_opened" end
    C.toOrders(menu.instance)
    return true
end

function C.flushTalk()
    if #C.talk.queue == 0 then return 0 end
    local list = C.talk.queue
    C.talk.queue = {}
    for _, e in ipairs(list) do C.openTalk(e.player, e.uid) end
    return #list
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() if #C.talk.queue > 0 then pcall(C.flushTalk) end end)
end

-- A line for this step, picked by a number.
function C.lineFor(step, pick)
    local set = C.lines[step]
    if set == nil then return nil end
    return set[((tonumber(pick) or 0) % #set) + 1]
end

-- Shout it: the game's shout animation, voice and noise, with our words.
function C.shout(player, text)
    J.call(player, "playEmote", "shout")
    J.call(player, "playerVoiceSound", "ShoutHey")
    if text then J.call(player, "Say", text) end
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    if type(addSound) == "function" and tonumber(x) then pcall(addSound, player, x, y, z, C.shoutRadius, C.shoutRadius) end
end

-- Q tapped while aiming a gun: shout for the next step with whoever's in your sights and
-- send it to the server. Returns true when it handled the shout (the game's own is skipped).
function C.act(player, now)
    if not J.enabled("intimidation") or player == nil or not C.aimingGun(player) then return false end
    local mode = I.mode()
    if mode == "talk" then return false end
    local _, vehicle = J.call(player, "getVehicle")
    if vehicle ~= nil then return false end
    local uid = C.target(player)
    if uid == nil then return false end
    now = now or J.nowMs()
    local step, ask
    if mode == "alife" then step, ask = C.step14(player, uid) else step = C.stepFor(player, uid) end
    local pick = type(ZombRand) == "function" and ZombRand(1000) or math.random(0, 999)
    if now - (C.lastStepMs[uid] or -1e12) < C.stepGapMs then
        C.shout(player, C.lineFor("hurry", pick))
        return true
    end
    C.lastStepMs[uid] = now
    C.shout(player, C.lineFor(step, pick))
    if mode == "alife" then   -- (steps done come back from the server: I.note14)
        if ask then C.talk.asked[uid] = { untilMs = J.nowMs() + C.talk.askMs, player = player } end
        if step ~= "stay" then send(player, "holdup14", { uid = uid, step = step }) end
        return true
    end
    if step == "disarm" or step == "pockets" then
        C.done[uid] = C.done[uid] or {}
        C.done[uid][step] = true
    end
    if step ~= "stay" then send(player, "intimidate", { uid = uid, step = step }) end
    return true
end

-- A short tap of the shout key (a long press opens the emote wheel).
function C.onKeyStart(key)
    local ok, isShout = pcall(function() return getCore():isKey("Shout", key) end)
    if ok and isShout then C.pressedAtMs = J.nowMs() end
end

-- Was this key release a short tap of the shout key (no emote wheel open)?
function C.tapped(key)
    local ok, isShout = pcall(function() return getCore():isKey("Shout", key) end)
    if not (ok and isShout) or C.pressedAtMs == nil then return false end
    local tap = J.nowMs() - C.pressedAtMs < C.tapMs
    C.pressedAtMs = nil
    local okMenu, menu = pcall(getPlayerRadialMenu, 0)
    local _, visible = J.call(okMenu and menu or nil, "isReallyVisible")
    return tap and visible ~= true
end

-- The game shouts from ISEmoteRadialMenu.onKeyReleased (registered at game start, so it picks
-- up this version): a tap aimed at an A-Life NPC is ours instead.
C.vanillaRelease = C.vanillaRelease or (ISEmoteRadialMenu and ISEmoteRadialMenu.onKeyReleased)
if C.vanillaRelease ~= nil then
    ISEmoteRadialMenu.onKeyReleased = function(key)
        local ok, handled = pcall(function() return C.tapped(key) and C.act(getSpecificPlayer(0)) end)
        if ok and handled then return end
        return C.vanillaRelease(key)
    end
end

-- Without the game's handler (it changed?): shout alongside the game's own.
function C.onKey(key)
    if C.tapped(key) then C.act(getSpecificPlayer(0)) end
end

if Events ~= nil then
    if Events.OnKeyStartPressed then Events.OnKeyStartPressed.Add(function(key) pcall(C.onKeyStart, key) end) end
    if C.vanillaRelease == nil and Events.OnKeyPressed then Events.OnKeyPressed.Add(function(key) pcall(C.onKey, key) end) end
end

-- ---------------------------------------------------------------- menu for captives
local function squareOf(player, worldObjects)
    local object = type(worldObjects) == "table" and worldObjects[1] or nil
    local ok, square = J.call(object, "getSquare")
    if ok and square ~= nil then return square end
    local _, own = J.call(player, "getSquare")
    return own
end

-- NPCs near the clicked square who surrendered to this player: { uid, name }.
function C.captivesNear(player, square)
    local found = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local key = J.playerKey(player)
    if actors == nil then return found end
    for _, near in ipairs(J.Menu.shellsNear(square, C.radius, player)) do
        local uid = near.uid
        local record = actors.read(uid)
        local m = record and record.memory or {}
        local told = (C.captives[uid] or 0) > J.nowMs()
        if told or I.heldBy(m, key) then
            found[#found + 1] = { uid = uid, name = J.shownName(record, player, J.t("IGUI_ALJ_Holdup_Someone")), shell = near.shell }
        end
    end
    return found
end

if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        if module == J.MODULE and command == "holdup14" and type(args) == "table" then
            I.note14(args.uid, args)
            return
        end
        if module == J.MODULE and command == "captiveFree" and type(args) == "table" and args.uid then
            C.captives[args.uid], C.done[args.uid] = nil, nil
            return
        end
        if module ~= J.MODULE or command ~= "captives" or type(args) ~= "table" then return end
        local untilMs = J.nowMs() + (tonumber(args.seconds) or 600) * 1000
        for _, uid in ipairs(type(args.uids) == "table" and args.uids or {}) do C.captives[uid] = untilMs end
    end)
end

J.Menu.provide(45, function(ctx)
    if not I.ours() or ctx.menu == nil then return end
    local player = getSpecificPlayer(ctx.playerNum)
    if player == nil then return end
    for _, c in ipairs(C.captivesNear(player, squareOf(player, ctx.worldObjects))) do
        local option = ctx.menu:addOption(J.t("ContextMenu_ALJ_Holdup_Surrendered", c.name))
        local sub = ISContextMenu:getNew(ctx.menu)
        ctx.menu:addSubMenu(option, sub)
        sub:addOption(J.t("ContextMenu_ALJ_Holdup_DropWeapon"), player, function(p) send(p, "captive", { op = "disarm", uid = c.uid }) end)
        sub:addOption(J.t("ContextMenu_ALJ_Holdup_EmptyPockets"), player, function(p) send(p, "captive", { op = "pockets", uid = c.uid }) end)
        sub:addOption(J.t("ContextMenu_ALJ_Holdup_LetGo"), player, function(p)
            C.captives[c.uid] = nil
            send(p, "captive", { op = "release", uid = c.uid })
        end)
        J.Menu.tieAll(sub, c.shell)
    end
end)

return C
