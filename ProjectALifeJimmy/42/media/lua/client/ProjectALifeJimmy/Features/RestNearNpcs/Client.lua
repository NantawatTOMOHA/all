-- Resting near NPCs, the player's side: sleep, fast-forward, panic, the jump-scare sound and foraging next to friendly NPCs
-- (shared Features/RestNearNpcs/RestNearNpcs.lua decides who may still stop you: R.verdict).
--   Sleep       the game's Lua asks the player's Stats "any zombies?" before it lets you sleep
--               (ISWorldObjectContextMenu.onSleepWalkToComplete, the vehicle radial menu). When only harmless NPCs are
--               about, the game's own function runs inside a "calm window" (R.calmly): for its duration those getters
--               read 0 for this player, to Lua callers only, so its tiredness, pain and panic rules still apply. Java
--               reads the counter itself (SleepingEvent wakes a sleeper in a panic for anything "very close"), so a
--               sleep let through starts at the next OnTick, never inside the player's own update (C.sleepLater). The
--               Sleep option itself is built in Java (ISWorldObjectContextMenuLogic.doSleepOption) and can't be
--               wrapped: it is corrected afterwards, in OnFillWorldObjectContextMenu.
--   Panic       every NPC that comes into view raises panic like a zombie would (BodyDamage.UpdatePanicState), and
--               panic refuses sleep: a rise that comes with a new sighting is put back when everybody new in view is a
--               harmless NPC (the shared file's R.panicStep). The game works panic out here in single player only; for
--               an MP client the server does, and runs the same step there.
--   Jump scare  IsoPlayer.updateLOS plays "ZombieSurprisedPlayer" when a "zombie" is suddenly in view within 3 tiles
--               after 600 ticks with none in view (its timer, timeSinceLastStab). While a harmless NPC is near and
--               nothing else is, the timer is held under 600 (C.scareStep), and armed again when they've gone.
--   Fast-forward (single player) IsoPlayer.updateLOS drops the speed to normal for any "zombie" within 4 tiles, every
--               frame, after OnPlayerUpdate and before the frame's time is counted. The one piece of Lua the game runs
--               in between is the current timed action's isValid, so that is where the speed is put back (C.tick):
--               through the action the player is doing (C.hook), or with nothing queued, through an invisible one of
--               ours (KeepAction.lua). The speed the player wants is what's in use at each OnPlayerUpdate: moving,
--               falling, pressing Play or a zombie's drop all show there as normal speed, and nothing is put back after.
--               Any key of the player's own (but the speed keys) ends our action first, and keeps it away while held
--               and for C.holdMs after: the game's hotkeys and the interact key refuse while an action runs.
--               The drop can't be stopped where it happens (Java, every frame a "zombie" is in view that near), so each
--               frame beside an NPC is one drop and one put back, both before the frame's time is counted (GameTime.update
--               runs after the world's update): nothing shows at normal speed. A frame whose drop isn't put back ends the
--               wish. What happened to the last drop, how many are put back a second, and why fast-forward last ended are
--               kept for the Status panel and the self-test (C.ff).
--   Foraging    ISSearchManager.checkShouldDisable, through the calm window.
-- Every number is in docs/tuning.md ("Resting near NPCs").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/RestNearNpcs/RestNearNpcs"
require "ProjectALifeJimmy/Features/RestNearNpcs/KeepAction"
local J = ProjectALifeJimmy
local R = J.RestNearNpcs

local C = R.client or {}
R.client = C
C.getters = { "getNumVisibleZombies", "getNumChasingZombies", "getNumVeryCloseZombies", "getVisibleZombies" }
C.multipliers = { [2] = 5, [3] = 20, [4] = 40 }   -- the game's own, per speed (SpeedControls)
C.runTiles = 4          -- tiles a game second a running NPC covers (how far one gets between two looks: C.keepTiles)
C.quitMs = 3000         -- our invisible action ends after this long unneeded
C.holdMs = 1000         -- ... and isn't added again for this long after a key of the player's own was last down
C.speedKeys = { "PAUSE", "NORMAL_SPEED", "FAST_FORWARD_X1", "FAST_FORWARD_X2", "FAST_FORWARD_X3" }   -- (KeybindId: never end it)
C.forageNoteMs = 60000  -- "search mode kept" is counted once in this long
C.scareTiles = 6        -- a harmless NPC this near, seen or not, holds the game's jump-scare sound back ...
C.scareThreatTiles = 9  -- ... unless anybody else (a zombie, a hostile or unknown NPC) is this near, seen or not
C.scareArmed = 600      -- the game's own: the sound plays only with its timer at this or more (IsoPlayer.updateLOS)
C.scareHold = 540       -- ... so the timer is held here
C.scareFloorMs = 100    -- while held, looked at again this often at most (but at once when the cell's list of bodies changes)
C.sleepKeys = { "ContextMenu_Sleep", "ContextMenu_SleepOnGround", "ContextMenu_SleepOnGroundPillow" }
C.scare = {}            -- player -> { capped (our hold is what keeps the timer down), hold, at (the last look), size and
                        -- last (the cell's list of bodies as that look found it), held }
C.neededAt = {}         -- player -> when our invisible action was last needed
C.holdUntil = {}        -- player -> our invisible action isn't added before this (a key of theirs was down)
C.pending = {}          -- sleeps let through, waiting for the next OnTick: { original, args }
C.sleepReads = 2        -- in a sleep let through, each zombie getter answers 0 this often at most (the game's check reads
                        -- each once; one more for a mod's own check in front of it), then the real count
C.want = nil            -- { speed, mult }: the fast-forward the player asked for (single player)
C.dropNoteMs = 1000     -- while every drop is put back, which body dropped it is looked up again this often at most
C.ff = { drops = 0, failed = 0, rate = 0, n = 0 }   -- the drops C.tick saw: how many, how many not put back, put backs a
                        -- second over the last full second (rate; n counts the current one from windowAt), the last
                        -- drop (last) and the last time the wish ended (lost)
C.seen = {}             -- player -> the drop C.tick saw since their last update, if any
C.whyNot = {}           -- player -> why our invisible action wasn't needed at their last update ({ why, reasons, who, blocker })

local function logError(what, err)
    R.metrics.errors = R.metrics.errors + 1
    if R.metrics.errors <= 3 then J.log("rest near npcs: " .. what .. ": " .. tostring(err)) end
end

local function pack(...) return { n = select("#", ...), ... } end

-- ---------------------------------------------------------------- the calm window
-- Asleep, as far as resting near NPCs goes: this player, or every player (single player's sleep speed). Nothing of
-- ours touches the counters, the speed or the action queue then: sleep is the game's.
function C.asleep(player)
    local _, asleep = J.call(player, "isAsleep")
    if asleep == true then return true end
    if IsoPlayer ~= nil and type(IsoPlayer.allPlayersAsleep) == "function" then
        local ok, all = pcall(IsoPlayer.allPlayersAsleep)
        if ok and all == true then return true end
    end
    return false
end

-- Run fn(...) with this player's Stats zombie getters reading 0, for Lua callers, for the call only. A Java object's
-- methods are looked up in its class's method table (getmetatable(object).__index, a plain table: the game's own
-- ObjectViewer reads it the same way), so the four getters are swapped there and put back whatever fn does; another
-- player's Stats still reads its real numbers. Without that table fn just runs (R.metrics.noWindow). An error in fn
-- is logged, not raised again (the game has reported it already), and nil is returned.
-- reads: each getter answers 0 this many times at most, then reads the real count (nil: no limit). Whatever the limit,
-- the window shuts the moment the player is asleep (a getter asked then puts every getter back first), and is never
-- opened for a player already asleep: a sleeping player's counters are never hidden.
function R.calmly(player, fn, ...)
    return C.calmFor(player, nil, fn, ...)
end

function C.calmFor(player, reads, fn, ...)
    local _, stats = J.call(player, "getStats")
    local meta = stats ~= nil and getmetatable(stats) or nil
    local index = type(meta) == "table" and meta.__index or nil
    if C.window ~= nil or C.asleep(player) then return fn(...) end   -- (already inside one; or asleep: never)
    if type(index) ~= "table" then
        R.metrics.noWindow = R.metrics.noWindow + 1
        return fn(...)
    end
    local saved, left = {}, {}
    local function shut()
        for name, real in pairs(saved) do index[name] = real end
        saved = {}
    end
    for _, name in ipairs(C.getters) do
        local real = index[name]
        if type(real) == "function" then
            saved[name], left[name] = real, reads
            index[name] = function(s, ...)
                if s == stats and saved[name] ~= nil then
                    if C.asleep(player) then
                        shut()
                    elseif left[name] == nil or left[name] > 0 then
                        if left[name] ~= nil then left[name] = left[name] - 1 end
                        return 0
                    end
                end
                return real(s, ...)
            end
        end
    end
    C.window = stats
    local out = pack(pcall(fn, ...))
    shut()
    C.window = nil
    if not out[1] then
        logError("the game's own function failed in the calm window", out[2])
        return nil
    end
    return unpack(out, 2, out.n)
end

-- Can the calm window be opened on this build? (the self-test and the status line)
function C.windowReady(player)
    local _, stats = J.call(player, "getStats")
    local meta = stats ~= nil and getmetatable(stats) or nil
    local index = type(meta) == "table" and meta.__index or nil
    if type(index) ~= "table" then return false end
    for _, name in ipairs(C.getters) do if type(index[name]) ~= "function" then return false end end
    return true
end

-- This player, when the game would say "not safe" and only harmless NPCs are about (looked at now), else nil.
function C.calmNow(player)
    if player == nil or not R.on() or not R.raised(player) then return nil end
    if not R.verdict(player, true).calm then return nil end
    return player
end

-- ---------------------------------------------------------------- the Sleep option the game built
local function startsWith(text, prefix) return string.sub(text, 1, #prefix) == prefix end

-- One option: greyed out with a tooltip that starts with "Not safe to sleep here." (the game writes the last rule that
-- failed, so too early, pain and panic all passed). Too rested still refuses, with the game's own words; else the
-- option works again and what's left of the tooltip (the bed's comfort) stays. Returns "open", "tired" or nil.
function C.fixOption(option, player, texts)
    local tip = type(option.toolTip) == "table" and option.toolTip or nil
    local text = tip and tip.description
    if option.notAvailable ~= true or type(text) ~= "string" or not startsWith(text, texts.notSafe) then return nil end
    local rest = string.sub(text, #texts.notSafe + 1)
    if startsWith(rest, " <BR> ") then rest = string.sub(rest, 7) end
    -- ("not safe" is only written when sleep needs tiredness: single player, or the server's SleepNeeded)
    local stat = CharacterStat and CharacterStat.FATIGUE
    if stat == nil then return nil end
    local _, stats = J.call(player, "getStats")
    local _, fatigue = J.call(stats, "get", stat)
    fatigue = tonumber(fatigue)
    if fatigue == nil then return nil end   -- (can't tell how tired: the game's answer stands)
    if fatigue <= 0.3 then
        tip.description = texts.notTired .. (rest ~= "" and (" <BR> " .. rest) or "")
        return "tired"
    end
    option.notAvailable = nil
    if rest == "" then option.toolTip = nil else tip.description = rest end
    return "open"
end

-- Every Sleep option in a menu and its submenus (on a bed it sits in the bed's submenu).
function C.sleepOptions(context, names, out, depth)
    out, depth = out or {}, depth or 0
    if type(context) ~= "table" or type(context.options) ~= "table" or depth > 3 then return out end
    for i = 1, (tonumber(context.numOptions) or 1) - 1 do
        local option = context.options[i]
        if type(option) == "table" then
            if names[option.name] and option.notAvailable == true then out[#out + 1] = option end
            if option.subOption ~= nil and type(context.getSubMenu) == "function" then
                local ok, sub = pcall(context.getSubMenu, context, option.subOption)
                if ok and sub ~= nil and sub ~= context then C.sleepOptions(sub, names, out, depth + 1) end
            end
        end
    end
    return out
end

function C.fixMenu(playerNum, context, worldobjects, test)
    if test or not R.on() or type(getSpecificPlayer) ~= "function" then return 0 end
    local okP, player = pcall(getSpecificPlayer, playerNum)
    if not okP or player == nil then return 0 end
    local names = {}
    for _, key in ipairs(C.sleepKeys) do names[J.t(key)] = true end
    local found = C.sleepOptions(context, names)
    if #found == 0 then return 0 end
    local texts = { notSafe = J.t("IGUI_Sleep_NotSafe"), notTired = J.t("IGUI_Sleep_NotTiredEnough") }
    local wrong = false
    for _, option in ipairs(found) do
        local tip = type(option.toolTip) == "table" and option.toolTip.description or nil
        if type(tip) == "string" and startsWith(tip, texts.notSafe) then wrong = true end
    end
    if not wrong or not R.verdict(player, true).calm then return 0 end
    local n = 0
    for _, option in ipairs(found) do
        if C.fixOption(option, player, texts) ~= nil then n = n + 1 end
    end
    if n > 0 then R.metrics.menus = R.metrics.menus + 1 end
    return n
end

-- ---------------------------------------------------------------- panic
-- Panic at a friendly face is put back where the game works panic out (R.panicStep, the shared file): here in single
-- player. On an MP client the game doesn't (BodyDamage.Update returns at once there): the server does, sends every stat
-- each second (the PlayerStats packet: the client's own value is overwritten), and runs the same step itself.
-- On A-Life 1.4, while its own calm covers this player (R.calmCovers) no panic rises for a sighting, and our last look
-- is dropped, so the step after it starts afresh (as on waking) instead of comparing with panic from before.
function C.panic(player)
    if J.isMultiplayerClient() then return false end
    if R.calmCovers(player) then
        R.seen[player] = nil
        return false
    end
    return R.panicStep(player)
end

-- ---------------------------------------------------------------- the jump-scare sound
-- IsoPlayer.updateLOS, at the end of each look round, on the player's own machine (never a server):
--   very close (a "zombie" in view within 3 tiles) > 0, and 0 at the last look; in view > 0, and 0 at the last look;
--   timeSinceLastStab >= 600  ->  play "ZombieSurprisedPlayer", timer = 0
--   in view > 0  ->  timer = 0;   timer < 600  ->  timer += the frame's ticks (30 a second at normal speed)
-- So the timer is "ticks since anything was last in view, up to 600 (20 s)", and an NPC stepping out from behind a door
-- or a corner next to you plays the sound like a zombie would.

-- The cell's zombie bodies as one cheap read: how many the list holds, the last of them, and the list. The game adds a
-- new body at the end (VirtualZombieManager.createRealZombieAlways: the list's add), so either one differing from what a
-- look saw means a body was added or taken away since.
function C.scareBodies()
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    size = tonumber(size) or 0
    local last = nil
    if size > 0 then
        local _, body = J.call(list, "get", size - 1)
        last = body
    end
    return size, last, list
end

-- Is a harmless NPC within C.scareTiles of this player, seen or not (the game needs it in view within 3: the rest is
-- what two people cover between two looks), with nobody else within C.scareThreatTiles (a real zombie, a hostile or
-- unknown NPC: then the sound is the game's to play)? Every zombie body in the cell, any floor. Also returns what
-- C.scareBodies read of the list it walked (how many, the last).
function C.scareLook(player, now)
    local size, last, list = C.scareBodies()
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    px, py = tonumber(px), tonumber(py)
    if px == nil or py == nil then return false, size, last end
    local near, wide = C.scareTiles * C.scareTiles, C.scareThreatTiles * C.scareThreatTiles
    local key, asked, friend = nil, false, false
    for i = 0, size - 1 do
        local _, zombie = J.call(list, "get", i)
        local _, zx = J.call(zombie, "getX")
        local _, zy = J.call(zombie, "getY")
        zx, zy = tonumber(zx), tonumber(zy)
        if zx ~= nil and zy ~= nil then
            local d2 = (zx - px) ^ 2 + (zy - py) ^ 2
            if d2 <= wide and R.alive(zombie) then
                if not asked then key, asked = J.playerKey(player), true end
                if R.threat(zombie, player, key, now, true) ~= nil then return false, size, last end
                if d2 <= near then friend = true end
            end
        end
    end
    return friend, size, last
end

-- How long a look that said "hold" stands in for the next: R.cacheMs at normal speed, less in proportion when
-- fast-forwarding (people cover more ground between two looks), never under C.scareFloorMs (each look walks the cell's
-- zombies: at 20x and 40x that was every frame).
function C.scareMs()
    local mult = 1
    if type(getGameTime) == "function" then
        local ok, gameTime = pcall(getGameTime)
        local _, m = J.call(ok and gameTime or nil, "getTrueMultiplier")
        mult = tonumber(m) or 1
    end
    return math.max(C.scareFloorMs, R.cacheMs / math.max(1, mult))
end

-- Is it time to look again? Not holding (the last look found no harmless NPC near, or a threat): every R.cacheMs of
-- real time at any speed; a hold that starts late only lets the game's own sound play, and this is the state of a
-- player alone, where each look is a walk over the cell for nothing. Holding: a wrong answer silences a real zombie,
-- so every C.scareMs, and at once when the cell's list of bodies isn't the one the last look walked (C.scareBodies,
-- read each update: the game creates a building's zombies when the building is first seen, a step from the door you
-- just opened, and at the start of the frame, before this update).
function C.scareDue(s, now)
    if s.at == nil or now < s.at then return true end
    if not (s.hold or s.capped) then return now - s.at >= R.cacheMs end
    if now - s.at >= C.scareMs() then return true end
    local size, last = C.scareBodies()
    return size ~= s.size or last ~= s.last
end

-- Our hold is over for this player: when it is what kept the timer down, the timer is armed again (the game would
-- have had it at 600 all along), so a zombie that turns up next plays the sound as it always did.
function C.scareRelease(player, s)
    if s == nil or not s.capped then return false end
    s.capped = false
    J.call(player, "setTimeSinceLastStab", C.scareArmed)
    return true
end

-- Each update of a local player, before the game looks round them. Armed (600 or more) with a harmless NPC near and
-- nobody else: down to C.scareHold, and "capped". The game zeroes the timer itself whenever anything is in view; a
-- timer found below C.scareHold is the game's own count again (not capped: nothing to give back). Nothing is looked at
-- while the timer is neither armed nor capped by us (anything in view within the last 20 s: the usual case beside an
-- NPC you can see), nor while the player is asleep (the game's look round sees nobody then, so the sound can't play,
-- and it wakes them after that look round, so the next update comes first: by then the last look is as old as the
-- sleep). Returns true when the timer was capped in this update.
-- On A-Life 1.4, while its own calm covers this player (R.calmCovers) it holds the timer under 600 itself: ours lets go
-- without arming it again (a timer put back to 600 then could play the sound before its hold comes round).
function C.scareStep(player, now)
    if R.calmCovers(player) then
        local s = C.scare[player]
        if s ~= nil then s.capped, s.hold = false, false end
        return false
    end
    local okT, t = J.call(player, "getTimeSinceLastStab")
    t = tonumber(t)
    if not okT or t == nil or not J.has(player, "setTimeSinceLastStab") then return false end
    local s = C.scare[player]
    if s == nil then
        if t < C.scareArmed then return false end
        s = { capped = false, hold = false }
        C.scare[player] = s
    end
    if s.capped and t < C.scareHold then s.capped = false end
    if t < C.scareArmed and not s.capped then return false end
    local _, asleep = J.call(player, "isAsleep")
    if asleep == true then return false end
    now = now or J.nowMs()
    if C.scareDue(s, now) then
        local ok, hold, size, last = pcall(C.scareLook, player, now)
        if not ok then
            logError("the look round for the jump-scare sound failed", hold)
            hold, size, last = false, nil, nil
        end
        s.at, s.hold, s.size, s.last = now, hold == true, size, last
    end
    if not s.hold then
        C.scareRelease(player, s)
        return false
    end
    if t < C.scareArmed then return false end
    J.call(player, "setTimeSinceLastStab", C.scareHold)
    local _, after = J.call(player, "getTimeSinceLastStab")
    s.held = { from = t, to = tonumber(after), at = now }
    if not s.capped then R.metrics.scares = R.metrics.scares + 1 end
    s.capped = true
    return true
end

-- Switched off mid-game: every timer of ours is handed back.
function C.scareOff()
    for player, s in pairs(C.scare) do C.scareRelease(player, s) end
    C.scare = {}
end

-- The timer and our hold for this player, in words (the self-test; plain English, for the log).
function C.describeScare(player)
    local okT, t = J.call(player, "getTimeSinceLastStab")
    if not okT or tonumber(t) == nil or not J.has(player, "setTimeSinceLastStab") then
        return "the game's jump-scare timer can't be read or set on this build: the sound keeps the game's own rules"
    end
    local s = C.scare[player]
    local held = s and s.held
    return string.format("jump-scare timer %.0f of %d (%s)%s; held back %d time(s) this session", tonumber(t), C.scareArmed,
        (s and s.capped) and "held by us" or (tonumber(t) >= C.scareArmed and "armed" or "the game's own count"),
        held and string.format(", last held %.0f -> %s", held.from, tostring(held.to)) or "", R.metrics.scares)
end

-- ---------------------------------------------------------------- fast-forward (single player)
local function speedNow()
    if type(getGameSpeed) ~= "function" then return nil end
    local ok, speed = pcall(getGameSpeed)
    return ok and tonumber(speed) or nil
end

-- The time multiplier in use (1 normal; 5, 20, 40 fast-forward), or nil.
local function multiplierNow()
    if type(getGameTime) ~= "function" then return nil end
    local ok, gameTime = pcall(getGameTime)
    local _, m = J.call(ok and gameTime or nil, "getTrueMultiplier")
    return tonumber(m)
end

-- Did the player move on their own input this frame? The game puts the speed back to normal for that
-- (IsoPlayer.updateMovementFromInput) after OnPlayerUpdate, so the wish recorded there is one frame out of date when
-- the action's isValid runs. Walking a path (a walk-to action) sets the same flag with nothing dropped: that isn't it.
function C.moved(player)
    local _, moved = J.call(player, "isJustMoved")
    if moved ~= true then return false end
    local _, path = J.call(player, "hasPath")
    if path ~= true then return true end
    local _, pressed = J.call(player, "pressedMovement", false)
    return pressed == true
end

-- Who the game dropped the speed for: the nearest "zombie" body it has in view on the player's floor within its own
-- reach (IsoPlayer.updateLOS: 4 tiles, 7 with more than 4 in view), as R.bodyOf has it, or nil.
function C.dropBody(player)
    local list, size = R.spotted(player)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    px, py, pz = tonumber(px), tonumber(py), tonumber(pz) or 0
    if list == nil or px == nil or py == nil then return nil end
    local visible = R.counters(player)
    local reach = visible > 4 and 7 or 4
    local best, bestD2 = nil, reach * reach
    for i = 0, size - 1 do
        local _, body = J.call(list, "get", i)
        if body ~= nil and body ~= player and J.isa(body, "IsoZombie") then
            local _, x = J.call(body, "getX")
            local _, y = J.call(body, "getY")
            local _, z = J.call(body, "getZ")
            x, y, z = tonumber(x), tonumber(y), tonumber(z) or 0
            if x ~= nil and y ~= nil and math.floor(z) == math.floor(pz) then
                local d2 = (x - px) ^ 2 + (y - py) ^ 2
                if d2 < bestD2 then best, bestD2 = body, d2 end
            end
        end
    end
    if best == nil then return nil end
    return R.bodyOf(best, R.uidOf(best), { x = px, y = py }, player)
end

-- One drop C.tick saw, and what came of it: "restored", "moved" (the player's own: the wish ends), "blocked" (the verdict
-- v said no) or "set_failed" (the speed read back wasn't the one put back). Counted, and kept as C.ff.last with the body
-- the game dropped it for (looked up again at most every C.dropNoteMs while every drop is put back).
function C.noteDrop(player, outcome, v)
    local ff, now = C.ff, J.nowMs()
    C.seen[player] = true
    ff.drops = ff.drops + 1
    if outcome ~= "restored" then ff.failed = ff.failed + 1 end
    if ff.windowAt == nil or now < ff.windowAt then ff.windowAt, ff.n = now, 0 end
    if outcome == "restored" then ff.n = ff.n + 1 end
    if now - ff.windowAt >= 1000 then
        ff.rate = ff.n * 1000 / (now - ff.windowAt)
        ff.windowAt, ff.n = now, 0
    end
    local last = ff.last
    if last ~= nil and outcome == "restored" and last.outcome == "restored" and now >= last.noted and now - last.noted < C.dropNoteMs then
        last.at = now
        return last
    end
    local ok, body = pcall(C.dropBody, player)
    ff.last = { at = now, noted = now, outcome = outcome, by = ok and body or nil,
        why = v and v.why, reasons = v and v.reasons, who = v and v.who, blocker = v and v.by }
    return ff.last
end

-- Put the speed back after the game dropped it for a harmless NPC. Called from the current timed action's isValid:
-- after the drop (IsoPlayer.updateLOS: speed 1 and multiplier 1) and before the frame's time is counted. setGameSpeed
-- puts the multiplier back to 1, so the multiplier goes second. A drop for the player's own movement is the game's:
-- the wish ends there. Only a put back read back afterwards (the speed and the multiplier in use are the ones wanted)
-- is counted as kept.
function C.tick(player)
    local want = C.want
    if want == nil or player == nil or J.isMultiplayerClient() or not R.on() then return false end
    if C.asleep(player) then   -- (the game sets its own speed for sleep: never put ours back over it)
        C.want = nil
        return false
    end
    if speedNow() ~= 1 or (multiplierNow() or 1) > 1 then return false end
    if C.moved(player) then
        C.want = nil
        C.noteDrop(player, "moved")
        return false
    end
    local v = R.current(player, want.mult)
    if not v.calm then
        C.noteDrop(player, "blocked", v)
        return false
    end
    if want.speed ~= 1 and type(setGameSpeed) == "function" then pcall(setGameSpeed, want.speed) end
    local okT, gameTime = pcall(getGameTime)
    J.call(okT and gameTime or nil, "setMultiplier", want.mult)
    local speed, mult = speedNow(), multiplierNow()
    if speed ~= want.speed or mult == nil or mult < want.mult * 0.99 then
        -- (no half state: normal speed, as the game's drop left it, and the wish ends)
        if type(setGameSpeed) == "function" then pcall(setGameSpeed, 1) end
        J.call(okT and gameTime or nil, "setMultiplier", 1)
        C.want = nil
        C.noteDrop(player, "set_failed")
        return false
    end
    R.metrics.speedKept = R.metrics.speedKept + 1
    C.noteDrop(player, "restored")
    return true
end

-- The action the player is doing calls C.tick from its isValid from now on, and answers what it always answered.
-- (LuaTimedActionNew.valid reads the field off the action's own table first, so setting it here overrides the class's
-- for this one action; jimmyCalm marks it done.)
function C.hook(action)
    if type(action) ~= "table" or action.jimmyCalm == true then return false end
    local inner = action.isValid
    if type(inner) ~= "function" then return false end
    action.jimmyCalm = true
    action.isValid = function(self, ...)
        local ok, err = pcall(C.tick, self.character)
        if not ok then logError("putting the speed back failed", err) end
        return inner(self, ...)
    end
    return true
end

-- How near a harmless NPC must be for our invisible action to be worth keeping: R.nearTiles, plus what a running NPC
-- covers between two looks at this speed (40x: 4 tiles a game second x 40 x 0.25 s = 40 tiles).
function C.keepTiles(want)
    return R.nearTiles + C.runTiles * (tonumber(want and want.mult) or 1) * R.cacheMs / 1000
end

-- Is our invisible action needed now? The player wants fast-forward, isn't aiming, and a harmless NPC is near enough
-- to drop the speed before the next look, with nothing about that should stop it.
-- Why not is kept for this player (C.whyNot: "aiming", the verdict's reason, or "far": no harmless NPC that near).
function C.needed(player, now)
    local want = C.want
    if want == nil then return false end
    local _, aiming = J.call(player, "isAiming")
    if aiming == true then
        C.whyNot[player] = { why = "aiming" }
        return false
    end
    local v = R.verdict(player)
    if v.blockers > 0 then
        C.whyNot[player] = { why = v.why, reasons = v.reasons, who = v.who, blocker = v.by }
        return false
    end
    if v.nearest == nil or v.nearest > C.keepTiles(want) then
        C.whyNot[player] = { why = "far" }
        return false
    end
    C.whyNot[player] = nil
    C.neededAt[player] = now or J.nowMs()
    return true
end

-- Is the one action this player has running ours?
function C.onlyOurs(player)
    local queues = ISTimedActionQueue ~= nil and ISTimedActionQueue.queues or nil
    local queue = type(queues) == "table" and player ~= nil and queues[player] or nil
    local list = type(queue) == "table" and queue.queue or nil
    return type(list) == "table" and type(list[1]) == "table" and list[1].Type == "ISALJStayCalm" and list[2] == nil
end

-- One of the game's speed keys (pause, play, the three fast-forwards)? Those are how the player asks for speed.
function C.speedKey(key)
    if KeybindId == nil or type(getCore) ~= "function" then return false end
    local ok, core = pcall(getCore)
    if not ok or core == nil then return false end
    for _, name in ipairs(C.speedKeys) do
        local id = KeybindId[name]
        if id ~= nil then
            local _, is = J.call(core, "isKey", id, key)
            if is == true then return true end
        end
    end
    return false
end

-- Is our invisible action being kept away from this player (a key of theirs was down within C.holdMs)?
function C.held(player, now)
    local untilMs = C.holdUntil[player]
    if untilMs == nil then return false end
    now = now or J.nowMs()
    if now < untilMs and untilMs - now <= C.holdMs then return true end
    C.holdUntil[player] = nil
    return false
end

-- A key of the player's own goes down, or is still down (the keyboard is the first player's). The game's hotkeys
-- (hotbar slots, reload, rack, the light, emotes) do nothing while anything is in the action queue, and Java refuses
-- the interact key's bed, animal, sheet rope and butcher hook while an action runs (IsoGameCharacter
-- .forbidConcurrentAction, before any Lua is asked). So our action ends here, before either looks (the keyboard is read
-- before the player's update, and this handler is added when the file loads, ahead of the game's own, which it adds
-- as a game starts), and stays away while the key is held and C.holdMs after, so the release is handled with nothing
-- queued too. The cost: for that long an NPC within 4 tiles drops fast-forward as the game always did.
function C.onKey(key)
    if type(getSpecificPlayer) ~= "function" then return false end
    local ok, player = pcall(getSpecificPlayer, 0)
    if not ok or player == nil then return false end
    local now = J.nowMs()
    local ours = C.onlyOurs(player)
    if not ours and not C.held(player, now) then return false end   -- (nothing of ours about: the usual case)
    if C.speedKey(key) then return false end
    if ours then pcall(ISTimedActionQueue.clear, player) end
    C.holdUntil[player] = now + C.holdMs
    return ours
end

-- Each update of a local player, before the game looks round them (updateLOS): remember the speed and multiplier in
-- use as what they want, and make sure something will call C.tick this frame. Fast-forward is speed 2 or more, or
-- speed 1 with a multiplier above 1: unpausing with the pause key leaves the game like that (SpeedControlsHandler puts
-- speed 1 and the old multiplier back), still fast-forwarding. Asleep is the game's own fast-forward: not ours.
function C.speed(player)
    local speed, mult = speedNow(), multiplierNow()
    local fast = speed ~= nil and (speed >= 2 or (speed == 1 and (mult or 1) > 1))
    local seen = C.seen[player]
    C.seen[player] = nil
    if not fast or C.asleep(player) then
        if C.want ~= nil then C.noteLost(player, speed, seen) end
        C.want = nil
        return
    end
    local want = C.want or {}   -- (one table, not one a frame)
    want.speed, want.mult = speed, mult or C.multipliers[speed] or 1
    C.want = want
    if ISTimedActionQueue == nil or type(ISTimedActionQueue.getTimedActionQueue) ~= "function" then return end
    local queue = ISTimedActionQueue.getTimedActionQueue(player)
    local first = type(queue) == "table" and type(queue.queue) == "table" and queue.queue[1] or nil
    if first == nil then
        if C.held(player) then
            C.whyNot[player] = { why = "key_held" }
        elseif C.needed(player) and ISALJStayCalm ~= nil then
            ISTimedActionQueue.add(ISALJStayCalm:new(player))
        end
    elseif first.Type == "ISALJStayCalm" then
        C.needed(player)   -- (keeps it going: its update ends it C.quitMs after the last time it was needed)
    else
        C.hook(first)
    end
end

-- The wish for fast-forward ended at this update (speed: the speed in use now; seen: C.tick saw a drop since the last
-- update). Why, as C.ff.lost: "asleep", "paused" (speed 0), the outcome of the drop seen ("moved", "blocked",
-- "set_failed"; "after_restore" when that drop was put back and the speed fell again before this update: the speed keys,
-- or a drop later in the frame), else, with no drop seen: "moved" (the game's own drop for walking comes before this
-- update), "no_action" (nothing called C.tick: our invisible action wasn't needed, C.whyNot says why) or "speed_key"
-- (normal speed, pressed or set by the game).
function C.noteLost(player, speed, seen)
    local outcome, detail = nil, nil
    local last = C.ff.last
    if C.asleep(player) then outcome = "asleep"
    elseif speed == 0 then outcome = "paused"
    elseif seen and last ~= nil then
        outcome, detail = last.outcome, last
        if outcome == "restored" then outcome = "after_restore" end
    else
        local _, moved = J.call(player, "isJustMoved")
        if moved == true then outcome = "moved"
        elseif C.whyNot[player] ~= nil then outcome, detail = "no_action", C.whyNot[player]
        else outcome = "speed_key" end
    end
    detail = detail or {}
    C.ff.lost = { at = J.nowMs(), outcome = outcome, why = detail.why, reasons = detail.reasons, who = detail.who,
        blocker = detail.blocker, by = detail.by }
    return C.ff.lost
end

-- Every way a drop or an end can go, for its words (IGUI_ALJ_RestNear_Drop_<outcome>), and every reason our invisible
-- action wasn't needed or a verdict wasn't calm with nothing blocking (IGUI_ALJ_RestNear_Not_<why>).
C.outcomes = { "restored", "moved", "blocked", "set_failed", "asleep", "paused", "after_restore", "no_action", "speed_key" }
C.notKeys = { "aiming", "far", "key_held", "no_npc" }

local function notText(why)
    for _, known in ipairs(C.notKeys) do
        if known == why then return J.t("IGUI_ALJ_RestNear_Not_" .. why) end
    end
    return R.reasonText(why)
end

-- A kept drop or end in words: what came of it, what blocked (the verdict's reasons, or why our action wasn't needed)
-- and the body the game dropped the speed for.
function C.dropText(entry)
    if type(entry) ~= "table" then return "" end
    local text = J.t("IGUI_ALJ_RestNear_Drop_" .. tostring(entry.outcome))
    local reasons = entry.reasons ~= nil and R.reasonsText({ reasons = entry.reasons, who = entry.who, by = entry.blocker }) or ""
    if reasons ~= "" then
        text = text .. ": " .. reasons
    elseif entry.why ~= nil then
        text = text .. ": " .. notText(entry.why)
    end
    if type(entry.by) == "table" then text = text .. "; " .. J.t("IGUI_ALJ_RestNear_DroppedFor", R.bodyText(entry.by)) end
    return text
end

-- Put backs a second lately: the last full second's, or 0 once nothing has been counted for 2 s (no longer beside an NPC).
function C.rateNow(now)
    local ff = C.ff
    if ff.windowAt == nil or now < ff.windowAt or now - ff.windowAt > 2000 then return 0 end
    return ff.rate
end

-- The Status panel's fast-forward lines (single player): drops and put backs this session, how many a second lately,
-- the last drop and the last end, with how long ago.
function C.statusLines()
    if J.isMultiplayerClient() then return {} end
    local ff, now, lines = C.ff, J.nowMs(), {}
    local function ago(at) return math.max(0, math.floor((now - at) / 1000 + 0.5)) end
    if ff.last ~= nil then
        lines[#lines + 1] = J.t("IGUI_ALJ_RestNear_Speed", ff.drops, R.metrics.speedKept, string.format("%.0f", C.rateNow(now)),
            ago(ff.last.at), C.dropText(ff.last))
    end
    if ff.lost ~= nil then lines[#lines + 1] = J.t("IGUI_ALJ_RestNear_SpeedLost", ago(ff.lost.at), C.dropText(ff.lost)) end
    return lines
end

-- The same for the self-test's log (plain English).
function C.describeSpeed()
    local ff, now = C.ff, J.nowMs()
    local function entry(e)
        if e == nil then return "none" end
        local why = e.why and (" (" .. tostring(e.why) .. ")") or ""
        local by = type(e.blocker) == "table" and string.format(" blocked by %s at %s tiles", tostring(e.blocker.name or "a zombie"),
            e.blocker.tiles and string.format("%.1f", e.blocker.tiles) or "?") or ""
        local drop = type(e.by) == "table" and string.format(", dropped for %s at %s tiles", tostring(e.by.name or "a zombie"),
            e.by.tiles and string.format("%.1f", e.by.tiles) or "?") or ""
        return string.format("%s%s%s%s, %.0f s ago", tostring(e.outcome), why, by, drop, (now - e.at) / 1000)
    end
    return string.format("fast-forward: %d drops seen, %d put back (read back), %d not, %.0f put back a second lately; last drop: %s; last ended: %s",
        ff.drops, R.metrics.speedKept, ff.failed, C.rateNow(now), entry(ff.last), entry(ff.lost))
end

function C.onPlayerUpdate(player)
    if player == nil then return end
    if not R.on() then
        if not J.isEmpty(C.scare) then C.scareOff() end
        return
    end
    local _, here = J.call(player, "isLocalPlayer")
    if here ~= true then return end
    C.panic(player)
    C.scareStep(player)
    if not J.isMultiplayerClient() then C.speed(player) end   -- (an MP client has no speed controls)
end

-- ---------------------------------------------------------------- sleep: let through at a safe point in the frame
-- The calm window hides the counters from Lua only. Java's SleepingEvent.update (from GameTime.update, each frame a
-- player is asleep) reads the very-close count itself and, above 0, wakes them with +70 panic. The count is written by
-- updateLOS, which counts nothing for a player already asleep. So falling asleep inside the player's own update (a
-- walk-to-bed action's perform: after this frame's updateLOS, before this frame's GameTime.update) wakes them at once;
-- from OnTick (after GameTime.update; the next updateLOS runs asleep and writes 0) it doesn't. Every sleep let through
-- waits for the next OnTick, one per player (the last asked).
function C.sleepLater(original, playerNum, bed, ...)
    local entry = { original = original, args = pack(playerNum, bed, ...) }
    for i, waiting in ipairs(C.pending) do
        if waiting.args[1] == playerNum then
            C.pending[i] = entry
            return entry
        end
    end
    C.pending[#C.pending + 1] = entry
    return entry
end

-- One waiting sleep: the game's own function as it is, or in the calm window when only harmless NPCs are about.
function C.letThrough(p, original, args)
    if C.calmNow(p) == nil then
        local ok, err = pcall(original, unpack(args, 1, args.n))
        if not ok then logError("the game's own sleep function failed", err) end
        return
    end
    R.metrics.sleeps = R.metrics.sleeps + 1
    C.calmFor(p, C.sleepReads, original, unpack(args, 1, args.n))
end

-- The sleeps that were waiting (OnTick). Looked at again now: with a zombie in view since, the game's own function
-- runs as it is and refuses; a player asleep by now (another way in got there first) is left to sleep. Each one runs
-- once: the list is taken before any runs, so a sleep asked for while one runs (C.letting) never waits for the next tick.
-- The calm window covers the game's safety check only: each getter answers 0 at most C.sleepReads times and none once
-- the player is asleep, so what the game does after the check (falling asleep, the sleep speed, saving the game, every
-- mod's OnSave) reads the real counters, as it always did.
function C.runPending()
    local list = C.pending
    if #list == 0 then return 0 end
    C.pending = {}
    for _, entry in ipairs(list) do
        local args = entry.args
        local okP, p = false, nil
        if type(getSpecificPlayer) == "function" then okP, p = pcall(getSpecificPlayer, args[1]) end
        if okP and p ~= nil and not C.asleep(p) then
            C.letting = true
            local ok, err = pcall(C.letThrough, p, entry.original, args)
            C.letting = false   -- (always: left on, every later sleep would skip the check for the rest of the game)
            if not ok then logError("a sleep let through failed", err) end
        end
    end
    return #list
end

-- ---------------------------------------------------------------- install
function C.install()
    -- Sleep: every way in (a bed, sitting on one, the ground, a car seat, the joypad prompt) ends in this function.
    J.wrap("rest_near_npcs", "ISWorldObjectContextMenu", "onSleepWalkToComplete", function(original)
        return function(playerNum, bed, ...)
            -- (asked again while a sleep of ours runs, or by a player already asleep: the game's own function, at once)
            if C.letting then return original(playerNum, bed, ...) end
            local player
            if R.on() and type(getSpecificPlayer) == "function" then
                local ok, p = pcall(getSpecificPlayer, playerNum)
                if ok and p ~= nil and not C.asleep(p) then player = C.calmNow(p) end
            end
            if player == nil then return original(playerNum, bed, ...) end
            C.sleepLater(original, playerNum, bed, ...)
        end
    end)
    -- The vehicle radial menu builds its Sleep slice in Lua, with the same test.
    J.wrap("rest_near_npcs", "ISVehicleMenu", "showRadialMenu", function(original)
        return function(playerObj, ...)
            if C.calmNow(playerObj) == nil then return original(playerObj, ...) end
            R.metrics.radials = R.metrics.radials + 1
            return R.calmly(playerObj, original, playerObj, ...)
        end
    end)
    -- Search mode switches itself off for a "zombie" within 3 tiles (or three in view and three after you).
    J.wrap("rest_near_npcs", "ISSearchManager", "checkShouldDisable", function(original)
        return function(self, ...)
            local player = type(self) == "table" and self.character or nil
            if player == nil or not R.on() or not R.raised(player) or not R.verdict(player).calm then return original(self, ...) end
            local now = J.nowMs()
            if now - (C.forageAt or -C.forageNoteMs) >= C.forageNoteMs then
                C.forageAt = now
                R.metrics.forage = R.metrics.forage + 1
            end
            return R.calmly(player, original, self, ...)
        end
    end)
    -- Our invisible action isn't something to cancel: without this the cancel key (Esc by default, also the main
    -- menu's) would be used up stopping it, every time, and the menu would never open while it runs. (A window being
    -- opened or an emote can be cancelled the same way; neither happens with only our action running.)
    J.wrap("rest_near_npcs", "_G", "isPlayerDoingActionThatCanBeCancelled", function(original)
        return function(playerObj, ...)
            if C.onlyOurs(playerObj) then return false end
            return original(playerObj, ...)
        end
    end)
    -- (The interact key's bed and the game's hotkeys ask Java or the queue itself, where no wrap reaches: C.onKey.)
    if not C.eventsAdded and Events ~= nil then
        C.eventsAdded = true
        Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
            local ok, err = pcall(C.fixMenu, playerNum, context, worldobjects, test)
            if not ok then logError("the sleep menu fix failed", err) end
        end)
        Events.OnPlayerUpdate.Add(function(player)
            local ok, err = pcall(C.onPlayerUpdate, player)
            if not ok then logError("the player update failed", err) end
        end)
        Events.OnTick.Add(function()
            if #C.pending == 0 then return end
            local ok, err = pcall(C.runPending)
            if not ok then logError("a sleep let through failed", err) end
        end)
    end
end

-- The key handlers are added as this file loads, not at install: the game adds its own hotkey handlers as a game
-- starts, and a key must end our action before they look at the queue (handlers run in the order they were added).
-- With no action of ours running they do nothing.
if Events ~= nil and not C.keysAdded then
    C.keysAdded = true
    local function onKey(key)
        local ok, err = pcall(C.onKey, key)
        if not ok then logError("the key handler failed", err) end
    end
    Events.OnKeyStartPressed.Add(onKey)
    Events.OnKeyKeepPressed.Add(onKey)
end

return C
