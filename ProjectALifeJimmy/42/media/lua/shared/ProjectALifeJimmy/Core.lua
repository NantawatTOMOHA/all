-- Shared core for the patch: logging, sandbox options, and safe hooking of
-- A-Life's public functions. Every feature installs through J.addInstaller
-- so a missing A-Life function disables that feature instead of erroring.
-- Installation happens when a world starts (see installAll).

ProjectALifeJimmy = ProjectALifeJimmy or {}
local J = ProjectALifeJimmy

J.version = "0.8.3"
J.TAG = "[ALIFE-JIMMY]"
J.MODULE = "ProjectALifeJimmy" -- client/server command module name
J.status = J.status or {}
J.installers = J.installers or {}
J.wrapped = J.wrapped or {}

function J.log(message)
    print(J.TAG .. " " .. tostring(message))
end

-- Sandbox option under SandboxVars.ALifeJimmy, or the default if unset.
function J.opt(name, default)
    local vars = SandboxVars and SandboxVars.ALifeJimmy
    if type(vars) ~= "table" then return default end
    local value = vars[name] -- may legitimately be false
    if value == nil then return default end
    return value
end

-- Beds for residents (sandbox Residents_BedRule): "needed" (1: a crew moves in only with a free bed for each, and the
-- daily check sends anyone past the beds away), "comfort" (2, the default: anyone may move in whatever the beds; a bed of
-- their own rests them better, sleeping rough worse, and slowly wears their opinion of the base down, Residents/RoughSleep)
-- or "ignored" (3: beds change nothing). A world from before keeps its choice: the old Residents_NeedBeds switched off (it
-- was on by default) reads as "ignored" while this one is at its default. Shared: Needs and Injuries read it too.
J.bedRules = { "needed", "comfort", "ignored" }
function J.bedRule()
    local n = math.floor(tonumber(J.opt("Residents_BedRule", 2)) or 2)
    if n == 2 and J.opt("Residents_NeedBeds", true) == false then return "ignored" end
    return J.bedRules[n] or "comfort"
end

-- How well a resident rests (jimmyResident: tiredness taken off by rest in Needs, healing in Injuries): under "comfort"
-- J.bedRest.own in a bed of their own (jimmyResident.bed), J.bedRest.rough when they're known to have none (.rough:
-- Residents/BedAssign.lua found no free place in loaded quarters); 1 while that isn't known (their quarters not loaded
-- since they came, or beds set by hand with none of theirs found), under the other rules, or for anyone not a resident.
J.bedRest = { own = 1.25, rough = 0.8 }
function J.restFactor(resident)
    if type(resident) ~= "table" or J.bedRule() ~= "comfort" then return 1 end
    if type(resident.bed) == "table" then return J.bedRest.own end
    return resident.rough == true and J.bedRest.rough or 1
end

-- Server, or single player: the side that owns world state.
function J.isAuthority()
    return not (type(isClient) == "function" and isClient())
end

function J.isMultiplayerClient()
    return type(isClient) == "function" and isClient()
end

-- Call object:method(...) only if the method exists. The game reports errors
-- raised inside pcall (and pops them up in -debug), so never probe by calling
-- a method that may be missing, and never use error() for control flow.
-- Reading a missing method off a game object returns nil safely.
function J.has(object, method)
    return object ~= nil and object[method] ~= nil
end

-- x, y of a position table ({x, y}) as numbers, or nil. Records can carry partial
-- positions; doing maths on a nil inside pcall still pops an error in -debug.
function J.xy(position)
    if type(position) ~= "table" then return nil end
    local x, y = tonumber(position.x), tonumber(position.y)
    if x == nil or y == nil then return nil end
    return x, y
end

-- A stable roll in [0, 1) from text. The final Park-Miller rounds spread keys that differ
-- only in their last character (the same site or squad hour after hour); without them
-- those rolls came out nearly equal.
function J.hash01(text)
    local h = 5381
    text = tostring(text)
    for i = 1, #text do h = (h * 33 + string.byte(text, i)) % 2147483647 end
    for _ = 1, 3 do h = (h * 48271) % 2147483647 end
    return (h % 100000) / 100000
end

-- Add a choice to A-Life's conversation window. TalkIntents.choices is shared: the window
-- lists it on the client and the server looks the chosen id up in the same list, then
-- answers through Talk.respond with the id as the intent. Goes before the yes/no answers.
-- J.talkChoiceIds: every id of ours, with its feature (A-Life 1.5's question pool leaves them out: Services/TalkPool.lua).
J.talkChoiceIds = J.talkChoiceIds or {}
-- J.talkActs: the ids of ours (JIMMY_*) that do something (an invite, an order, the medic, a yes or no): A-Life's talk
-- patience (TalkSocial, Talk_AntiSpam) doesn't count them as repeats (J.socialGateWrap). A choice added with
-- jimmyQuestion = true (small talk) keeps A-Life's rule, and so do A-Life's own rows we answer (OFFER_ITEM, ASK_TRADE:
-- its gift rep and its limits on them stay its own).
J.talkActs = J.talkActs or {}
function J.addTalkChoice(feature, choice)
    local intents = ProjectALife and ProjectALife.TalkIntents
    if type(intents) ~= "table" or type(intents.choices) ~= "table" then
        J.status[feature] = "missing ProjectALife.TalkIntents.choices"
        return false
    end
    if type(choice) == "table" and choice.id ~= nil then
        J.talkChoiceIds[choice.id] = feature
        local ours = type(choice.id) == "string" and string.sub(choice.id, 1, 6) == "JIMMY_"
        J.talkActs[choice.id] = (ours and choice.jimmyQuestion ~= true) or nil
    end
    for _, c in ipairs(intents.choices) do if c.id == choice.id then return true end end
    local at = #intents.choices + 1
    for i, c in ipairs(intents.choices) do if c.answer then at = i break end end
    table.insert(intents.choices, at, choice)
    return true
end

-- ---------------------------------------------------------------- conversation
-- One hook on A-Life's Talk.respond (what runs when a player says something to an NPC or picks
-- a talk-menu choice), shared by every feature:
--   J.talkAnswer(id, order, fn(ctx) -> text, reason | nil)  answers instead of A-Life (lowest order
--                                                           first; the first answer wins)
--   J.on("talking", fn(ctx))   before A-Life replies        J.on("talked", fn(ctx))   after
-- ctx = { player, listener, record, text, now, choiceIntent, intent }; intent is worked out once
-- (the menu choice, else A-Life's classifier on what was typed). Runs where A-Life's talk runs.
J.talkAnswers = J.talkAnswers or {}

function J.talkAnswer(id, order, fn)
    for i, a in ipairs(J.talkAnswers) do if a.id == id then table.remove(J.talkAnswers, i) break end end
    table.insert(J.talkAnswers, { id = id, order = order, fn = fn })
    table.sort(J.talkAnswers, function(a, b) return a.order < b.order end)
end

function J.talkContext(player, listener, text, now, choiceIntent)
    local ctx = { player = player, listener = listener, text = text, now = now, choiceIntent = choiceIntent,
        record = type(listener) == "table" and type(listener.record) == "table" and listener.record or nil }
    local intent = choiceIntent
    local intents, data = ProjectALife and ProjectALife.TalkIntents, ProjectALife and ProjectALife.DialogueData
    if intent == nil and intents and type(intents.classify) == "function" and text ~= nil then
        local ok, found = pcall(intents.classify, text, false, data)
        if ok then intent = found end
    end
    ctx.intent = intent
    return ctx
end

function J.installTalkHook()
    J.wrap("talk", "ProjectALife.Talk", "respond", function(original)
        return function(player, listener, text, now, choiceIntent, ...)
            local ok, ctx = pcall(J.talkContext, player, listener, text, now, choiceIntent)
            if not ok then return original(player, listener, text, now, choiceIntent, ...) end
            -- A-Life hands a person (memory.person: its visitors) to VisitorTalk; our answers aren't theirs.
            local answers = J.talkAnswers
            local memory = type(ctx.record) == "table" and type(ctx.record.memory) == "table" and ctx.record.memory or nil
            if memory ~= nil and type(memory.person) == "table" then answers = {} end
            for _, a in ipairs(answers) do
                local okA, said, reason = pcall(a.fn, ctx)
                if not okA then J.log("talk answer " .. tostring(a.id) .. " failed: " .. tostring(said))
                elseif said ~= nil then return said, reason or "answered" end
            end
            J.emit("talking", ctx)
            local r1, r2, r3 = original(player, listener, text, now, choiceIntent, ...)
            J.emit("talked", ctx)
            return r1, r2, r3
        end
    end)
    -- (TalkSocial is A-Life's server Lua, as Talk.respond: where one resolves, so does the other)
    if J.resolve("ProjectALife.TalkSocial.gate") ~= nil then J.wrap("talk", "ProjectALife.TalkSocial", "gate", J.socialGateWrap) end
end

-- A-Life's talk patience (TalkSocial.gate) runs on a menu choice before Talk.respond, so before any answer of ours: the
-- same intent twice inside its repeat window (Talk_RepeatCooldownMinutes) gets "I just told you that" instead, and a
-- choice it doesn't know counts as an info question. Picking a base from the invite's list says the invite again a moment
-- later, so the pick never reached us; a second Wait here or Head home within the window never ran. For J.talkActs no
-- verdict (nil: go on), nothing counted against their patience. (Typed chat is gated inside Talk.respond, after our answers.)
-- Someone A-Life has made refuse to talk (worn out: their social row's refusal time, ru, still ahead) still refuses: A-Life
-- answers that one, and writes nothing for it.
function J.socialGateWrap(original)
    return function(player, listener, choice, ...)
        if type(choice) == "table" and choice.id ~= nil and J.talkActs[choice.id] == true and not J.talkRefusing(player, listener) then
            return nil
        end
        return original(player, listener, choice, ...)
    end
end

-- Is A-Life's talk patience refusing this player for now (TalkSocial: the row's ru, in world hours)?
function J.talkRefusing(player, listener)
    local S = ProjectALife and ProjectALife.TalkSocial
    if type(S) ~= "table" or type(S.rowOf) ~= "function" or type(S.keyOf) ~= "function" or type(S.hours) ~= "function" then return false end
    local record = type(listener) == "table" and listener.record or nil
    local okK, key = pcall(S.keyOf, player)
    if not okK then return false end
    local okR, row = pcall(S.rowOf, record, key)
    if not okR or type(row) ~= "table" or tonumber(row.ru) == nil then return false end
    local okH, now = pcall(S.hours)
    return okH and tonumber(now) ~= nil and tonumber(now) < tonumber(row.ru)
end

-- ---------------------------------------------------------------- walking to a spot (follow orders)
-- To send an NPC to a place, features give it an A-Life "follow" order aimed at something that stays put: a table with
-- getX/getY/getZ and jimmySpot = true (Residents' mover, Intimidation's flee, the Full test's W.order), or at someone
-- they must reach (Injuries' tending, order.jimmyExact). A-Life 1.3.14's follow stops DecisionLoop.followGap 1.8 tiles
-- short of whoever is followed and just stands within followHold 2.2 (DecisionLoop.followTarget, called through the
-- table from orderedTarget: ALifeDecisionLoop.lua 166-184), which is right behind a player and wrong for a spot: a post
-- 1.8 short, a patient out of bandaging reach (1.6). For our orders the spot is the target again, as 1.3.0's
-- orderedTarget answered. One shared hook in Core, whichever features are on (features never call each other).
function J.exactFollow(shell, spot)
    if type(spot) ~= "table" or tonumber(spot.x) == nil or tonumber(spot.y) == nil then return false end
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local order = uid ~= nil and type(decisions) == "table" and type(decisions.orders) == "table" and decisions.orders[uid] or nil
    if type(order) ~= "table" or order.kind ~= "follow" or order.player == nil then return false end
    local player = order.player
    if order.jimmyExact ~= true and not (type(player) == "table" and player.jimmySpot == true) then return false end
    -- (the spot asked about is that order's: orderedTarget passes where its player is)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    return tonumber(x) ~= nil and tonumber(y) ~= nil and math.abs(x - spot.x) < 0.01 and math.abs(y - spot.y) < 0.01
end

-- A-Life 1.3.14 refuses any walk within 1.5 tiles of the one goal per NPC it last gave up on, for 15 s after a body stood
-- frozen and 60 s after an opening it couldn't get round (Movement.goalRefused, ALifeMovement.lua 500-509). An order to a
-- spot asks for that same spot every think, so once it's refused A-Life's orders module answers nothing and the NPC stands
-- or patrols with the order on (the sixth Full test's move watch: "A-Life turned down a walk ... (movement_goal_refused);
-- doing idle/hold"). Then the nearest of J.spotRing tiles J.spotRingTiles round the spot that A-Life hasn't refused and
-- someone can stand on; once the refusal lapses the spot itself is asked again, so they walk the last tiles to it. None:
-- the spot (A-Life's refusal stands). Friendlies does the same for following a player (F.followSpot).
J.spotRing, J.spotRingTiles = 8, 2.1   -- (2.1: past the 1.5-tile refusal)

-- Is this tile a staircase's step (the square at floor z HasStairs)? The stand test says yes on a step (42.21 jar), but
-- a walk's end there is never reached: a body on the steps stands between the floors (z ~0.5 on the middle one), and
-- A-Life's arrival test counts the height (ALifeMovement.lua :402-406), so the walk freezes and the NPC is parked on
-- the stairs in everyone's way (review 2026-10-02: the ring tile round a refused stairs' foot, measured from the landing).
function J.stairStep(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), math.floor(tonumber(z) or 0))
    local _, steps = J.call(sq, "HasStairs")
    return steps == true
end

-- The ring tile round spot nearest to `from` ({ x, y }; default the spot) that A-Life hasn't refused this NPC, someone
-- can stand on (never a staircase's step: J.stairStep) and accept(tile) allows (optional), or nil; now: the clock to
-- read the refusal by (nil: A-Life's own).
-- The ring of J.unrefusedSpot, by uid: the residents' post module asks it too (its own walks never went through
-- followTarget, so a refused spot was asked for every second: Mover.lua M.evaluatePost).
function J.unrefusedTile(uid, spot, from, accept, now)
    local movement = ProjectALife and ProjectALife.Movement
    if movement == nil or type(movement.goalRefused) ~= "function" or uid == nil or type(spot) ~= "table" then return nil end
    local z = tonumber(spot.z) or 0
    local sx = type(from) == "table" and tonumber(from.x) or spot.x
    local sy = type(from) == "table" and tonumber(from.y) or spot.y
    local ring = {}
    for i = 1, J.spotRing do
        local a = (i - 1) * 2 * math.pi / J.spotRing
        local c = { x = spot.x + math.cos(a) * J.spotRingTiles, y = spot.y + math.sin(a) * J.spotRingTiles, z = z, i = i }
        c.d = (c.x - sx) ^ 2 + (c.y - sy) ^ 2
        ring[#ring + 1] = c
    end
    table.sort(ring, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i < b.i end)   -- (Kahlua's sort isn't stable)
    for _, c in ipairs(ring) do
        local okC, no = pcall(movement.goalRefused, uid, c, now)
        if okC and no ~= true and J.standable(c.x, c.y, z) and not J.stairStep(c.x, c.y, z) and (accept == nil or accept(c) == true) then
            J.metrics = J.metrics or {}
            J.metrics.spotsAround = (J.metrics.spotsAround or 0) + 1
            return { x = c.x, y = c.y, z = z }
        end
    end
    return nil
end

function J.unrefusedSpot(shell, spot)
    local movement = ProjectALife and ProjectALife.Movement
    if movement == nil or type(movement.goalRefused) ~= "function" then return spot end
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then return spot end
    local z = tonumber(spot.z) or 0
    local okR, refused = pcall(movement.goalRefused, uid, { x = spot.x, y = spot.y, z = z })
    if not (okR and refused == true) then return spot end
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    return J.unrefusedTile(uid, spot, { x = tonumber(sx) or spot.x, y = tonumber(sy) or spot.y }) or spot
end

function J.installFollowHook()
    J.wrap("orders", "ProjectALife.DecisionLoop", "followTarget", function(original)
        return function(shell, spot, ...)
            if J.exactFollow(shell, spot) then return J.unrefusedSpot(shell, spot) end
            return original(shell, spot, ...)
        end
    end)
end

-- ---------------------------------------------------------------- a player at rest (personal space)
-- A player sitting on furniture, resting or asleep is stood up by the game when anything the engine takes for a zombie
-- (an A-Life NPC's shell is one) stands on one of the 8 tiles round theirs (PlayerSitOnFurnitureState.isVisibleZombieNearby).
-- So an NPC told to stand by them keeps J.spaceTiles away and off those 8 tiles: followers through the "rest near NPCs"
-- feature's followTarget wrap. Shared here so anything that places an NPC can ask (features never call each other).
J.spaceTiles = 2.5

-- Is this player sitting on furniture, resting (the Rest action) or asleep?
function J.atRest(player)
    local _, asleep = J.call(player, "isAsleep")
    if asleep == true then return true end
    local _, sat = J.call(player, "isSittingOnFurniture")
    if sat == true then return true end
    local _, resting = J.call(player, "isResting")
    return resting == true
end

-- Is (x, y, z) inside the personal space of this player (given: whether or not they're at rest; the caller asks
-- J.atRest), or with no player, of any player at rest on this machine (the local ones, and in multiplayer the ones online)?
-- Their own floor only: within J.spaceTiles of them, or on their tile or one of the 8 round it.
function J.inPersonalSpace(x, y, z, player)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    if player ~= nil then
        local _, px = J.call(player, "getX")
        local _, py = J.call(player, "getY")
        local _, pz = J.call(player, "getZ")
        px, py = tonumber(px), tonumber(py)
        if px == nil or py == nil or J.floorOf(pz) ~= J.floorOf(z) then return false end
        if (x - px) ^ 2 + (y - py) ^ 2 < J.spaceTiles * J.spaceTiles then return true end
        return math.max(math.abs(math.floor(x) - math.floor(px)), math.abs(math.floor(y) - math.floor(py))) <= 1
    end
    local seen = {}
    local function crowds(p)
        if p == nil or seen[p] then return false end
        seen[p] = true
        return J.atRest(p) and J.inPersonalSpace(x, y, z, p)
    end
    if type(getSpecificPlayer) == "function" then
        for index = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, index)
            if ok and crowds(p) then return true end
        end
    end
    if J.isMultiplayer() and type(getOnlinePlayers) == "function" then
        local ok, list = pcall(getOnlinePlayers)
        local _, size = J.call(ok and list or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, p = J.call(list, "get", i)
            if crowds(p) then return true end
        end
    end
    return false
end

-- An A-Life NPC's name: the name their NPC Creation preset gives them (J.creatorName) until we've written it into the
-- record, then their own (memory: an admin rename after that wins), else the person name A-Life gave them
-- (memory.personName), else their profile's, else fallback. Not hidden for strangers: J.shownName does that.
function J.nameOf(record, fallback)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local creator = J.creatorName(m, type(record) == "table" and record.profileId or nil)
    if creator ~= nil and J.jimmyField(m, "jimmyCreatorName") ~= creator then return creator end
    if m.name or m.displayName then return tostring(m.name or m.displayName) end
    if type(m.personName) == "string" and m.personName ~= "" then return m.personName end
    local catalog = ProjectALife and ProjectALife.Catalog
    if type(record) == "table" and catalog and type(catalog.npc) == "function" then
        local ok, profile = pcall(catalog.npc, record.profileId)
        local name = ok and type(profile) == "table" and type(profile.general) == "table" and profile.general.name or nil
        if name and name ~= "" then return tostring(name) end
    end
    return fallback
end

-- The NPCs whose AI runs on this machine: on an MP client, the ones A-Life's Executor has
-- adopted; in single player, every NPC on screen (A-Life's Watchdog bindings; the Executor
-- isn't used there, so its list is always empty); on a dedicated server, none.
function J.aiUids()
    local alife = ProjectALife
    if type(isClient) == "function" and isClient() then
        local executor = alife and alife.Executor
        return executor and type(executor.order) == "table" and executor.order or {}
    end
    if type(isServer) == "function" and isServer() then return {} end
    local out, watchdog = {}, alife and alife.Watchdog
    for uid in pairs(watchdog and type(watchdog.bindings) == "table" and watchdog.bindings or {}) do out[#out + 1] = uid end
    table.sort(out)
    return out
end

-- The uid A-Life stamps on an NPC's zombie shell (modData ProjectALifeUID; a replica another client runs may carry only the
-- ALifeUID variable), or nil.
function J.shellUid(shell)
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" and type(data.ProjectALifeUID) == "string" and data.ProjectALifeUID ~= "" then return data.ProjectALifeUID end
    local _, v = J.call(shell, "GetVariable", "ALifeUID")
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

-- The zombie shell a container is carried by (its inventory, or a bag in it, bags in bags), or nil.
function J.containerShell(container)
    local c = container
    for _ = 1, 8 do
        if c == nil then return nil end
        local _, parent = J.call(c, "getParent")
        if parent ~= nil then
            if J.isa(parent, "IsoZombie") or J.shellUid(parent) ~= nil then return parent end
            return nil
        end
        local _, holder = J.call(c, "getContainingItem")
        if holder == nil then return nil end
        local _, outer = J.call(holder, "getContainer")
        c = outer
    end
    return nil
end

-- Take an item out of a container; on a server, clients holding that container are told.
-- On a dedicated server ItemContainer.Remove (and DoRemoveItem) first calls OnBeforeRemoveFromContainer, which for
-- food ages it and sends an ItemStats packet located through the container's parent. An NPC's zombie shell has no
-- square on the server, so building that packet throws (NullPointerException in ContainerID.set) for every food item,
-- and a RemoveInventoryItemFromContainer packet is located the same way. The hook does nothing else (InventoryItem's
-- is empty, InventoryContainer's only passes it to the food inside), so from a shell the server takes the item off the
-- list itself, does what Remove does around it (hands, dirty flags, hot save) and sends nothing: A-Life carries NPC
-- inventories to clients in its own records. Single player and MP clients send no packets and use Remove.
function J.removeItem(container, item)
    if container == nil or item == nil then return false end
    local server = type(isServer) == "function" and isServer() == true
    if server and J.containerShell(container) ~= nil then
        local okItems, items = J.call(container, "getItems")
        if okItems and J.has(items, "remove") then
            local _, character = J.call(container, "getCharacter")
            if character ~= nil then J.call(character, "removeFromHands", item) end
            local ok, removed = J.call(items, "remove", item)
            if not (ok and removed == true) then return false end
            J.call(item, "setContainer", nil)
            J.call(container, "setDrawDirty", true)
            J.call(container, "setDirty", true)
            local _, parent = J.call(container, "getParent")
            J.call(parent, "flagForHotSave")
            return true
        end
    end
    local ok = J.call(container, "Remove", item)
    if ok and server and type(sendRemoveItemFromContainer) == "function" then pcall(sendRemoveItemFromContainer, container, item) end
    return ok
end

-- An NPC's zombie shell loaded on this machine, or nil: A-Life's Watchdog binding (single player, the server), the
-- Executor's entry (the MP client running them), else the cell's zombies by the uid A-Life stamps on them (an MP client
-- that only sees them; onlineId, when given, as the last resort). The scan's answer is kept per uid while it still fits.
J.shellCache = J.shellCache or {}
function J.shellOf(uid, onlineId)
    if uid == nil then return nil end
    local alife = ProjectALife
    local watchdog = alife and alife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    if type(binding) == "table" and binding.shell ~= nil then return binding.shell end
    local executor = alife and alife.Executor
    local entry = executor and type(executor.executed) == "table" and executor.executed[uid] or nil
    if type(entry) == "table" and entry.shell ~= nil then return entry.shell end
    local cached = J.shellCache[uid]
    if cached ~= nil then
        local _, dead = J.call(cached, "isDead")
        local okSq, sq = J.call(cached, "getCurrentSquare")
        if dead ~= true and (not okSq or sq ~= nil) and J.shellUid(cached) == uid then return cached end
        J.shellCache[uid] = nil
    end
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    local byOnline
    onlineId = tonumber(onlineId)
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, z = J.call(list, "get", i)
        if z ~= nil then
            if J.shellUid(z) == uid then J.shellCache[uid] = z return z end
            if onlineId ~= nil and onlineId >= 0 and byOnline == nil then
                local _, id = J.call(z, "getOnlineID")
                if tonumber(id) == onlineId then byOnline = z end
            end
        end
    end
    return byOnline
end

-- Every A-Life NPC body loaded on this machine, as { { uid, shell } } (a fresh list; uids in order), without walking the
-- cell's zombies each time: A-Life's Watchdog bindings (single player, a server) and the Executor's entries (the NPCs an
-- MP client runs). An MP client also sees replicas other machines run, which only the cell's zombies carry: those come
-- from one walk of the cell every J.replicaScanMs (kept between walks), made only while the mirror has an NPC this client
-- doesn't run. A body that is dead or has left the world is skipped.
J.replicaScanMs = 1000
J.replicas = J.replicas or { at = nil, list = {} }
function J.npcShells(now)
    local alife = ProjectALife
    local out, seen = {}, {}
    local function add(uid, shell)
        if type(uid) ~= "string" or shell == nil or seen[uid] then return end
        local _, dead = J.call(shell, "isDead")
        if dead == true then return end
        seen[uid] = true
        out[#out + 1] = { uid = uid, shell = shell }
    end
    local watchdog = alife and alife.Watchdog
    for uid, binding in pairs(watchdog and type(watchdog.bindings) == "table" and watchdog.bindings or {}) do
        if type(binding) == "table" then add(uid, binding.shell) end
    end
    local executor = alife and alife.Executor
    for uid, entry in pairs(executor and type(executor.executed) == "table" and executor.executed or {}) do
        if type(entry) == "table" then add(uid, entry.shell) end
    end
    if J.isMultiplayerClient() then
        local records = executor and type(executor.mirror) == "table" and type(executor.mirror.records) == "table" and executor.mirror.records or {}
        local others = false
        for uid in pairs(records) do
            if not seen[uid] then others = true break end
        end
        if others then
            now = now or J.nowMs()
            local r = J.replicas
            if r.at == nil or now < r.at or now - r.at >= J.replicaScanMs then
                local list = {}
                local okCell, cell = false, nil
                if type(getCell) == "function" then okCell, cell = pcall(getCell) end
                local _, zombies = J.call(okCell and cell or nil, "getZombieList")
                local _, size = J.call(zombies, "size")
                for i = 0, (tonumber(size) or 0) - 1 do
                    local _, z = J.call(zombies, "get", i)
                    local uid = z ~= nil and J.shellUid(z) or nil
                    if uid ~= nil then list[#list + 1] = { uid = uid, shell = z } end
                end
                J.replicas = { at = now, list = list }
            end
            for _, entry in ipairs(J.replicas.list) do
                if records[entry.uid] ~= nil then add(entry.uid, entry.shell) end
            end
        end
    end
    table.sort(out, function(a, b) return a.uid < b.uid end)
    return out
end

-- Kahlua has no next(): use this for "is this table empty?".
-- One findThreat poll's skip budget, shared by every wrap that passes over a threat and asks A-Life again (ZombieFocus,
-- Residents' quiet sleep). Stacked, each wrap's re-asks ran the other's loop in full (up to 36 scans a poll); now every
-- scan after the first costs one skip from the poll's J.threatSkips, whichever wrap asks. J.threatPoll runs a wrap's
-- body: the outermost opens the budget. A body that fails gives A-Life's own answer (logged).
J.threatSkips = 5
J.threatPollState = J.threatPollState or { depth = 0, left = 0 }
function J.threatPoll(original, body, actor, shell, mode, ...)
    local p = J.threatPollState
    if p.depth == 0 then p.left = J.threatSkips end
    p.depth = p.depth + 1
    local ok, threat, flat, kind = pcall(body, original, actor, shell, mode, ...)
    p.depth = p.depth - 1
    if ok then return threat, flat, kind end
    J.log("findThreat filter failed: " .. tostring(threat))
    return original(actor, shell, mode, ...)
end

-- May a wrap ask again within this poll? Counts the skip when it may.
function J.threatSkip()
    local p = J.threatPollState
    if p.left <= 0 then return false end
    p.left = p.left - 1
    return true
end

function J.isEmpty(t)
    if type(t) ~= "table" then return true end
    for _ in pairs(t) do return false end
    return true
end

-- instanceof without errors. Some Java classes aren't exposed to Lua, and even
-- reading a field off one throws, so check the class before J.call on odd objects.
function J.isa(object, class)
    if object == nil or type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, object, class)
    return ok and yes == true
end

function J.call(object, method, ...)
    if object == nil or object[method] == nil then return false end
    return pcall(object[method], object, ...)
end

-- The room a square is in, as text (nil outside). B42 room ids are longs (cell << 32 | room index), past what a Lua
-- number holds exactly (2^53): tostring(getRoomID()) gave "9.85180457349943E15" for every room of a cell with nearby
-- indices, so marking one room as quarters took in its neighbours. getRoomIDString is the game's exact text.
function J.roomKey(square)
    local ok, key = J.call(square, "getRoomIDString")
    if not ok or type(key) ~= "string" then
        local _, id = J.call(square, "getRoomID")
        if id == nil then return nil end
        key = tostring(id)
    end
    if key == "-1" then return nil end
    return key
end

-- The old lossy form (rooms marked before 0.4.1 were saved with it), and whether a saved key is one (a point or an
-- exponent: "9.85180457349943E15").
function J.roomLegacyKey(square)
    local _, id = J.call(square, "getRoomID")
    if id == nil then return nil end
    return tostring(id)
end
function J.isLegacyRoomKey(key) return type(key) == "string" and string.find(key, "[%.eE]") ~= nil end

-- The floor a z is on. A replica's position can read 0.9999 on floor 1 (network smoothing), so a hair under counts.
function J.floorOf(z) return math.floor((tonumber(z) or 0) + 0.05) end

-- Can someone stand on this tile? Where the square is loaded: solid floor, not solid or blocked, no water, then the
-- engine's own test (walls within 0.3 of the centre, stairs edges, vehicles; any character will do, it only reads the
-- map). No square: assume so (not loaded here), unless strict (above the ground a missing square is usually open air).
function J.standable(x, y, z, strict)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    if sq == nil then return not strict end
    if sq.TreatAsSolidFloor == nil then return true end
    local _, floor = J.call(sq, "TreatAsSolidFloor")
    local _, solid = J.call(sq, "isSolid")
    local _, trans = J.call(sq, "isSolidTrans")
    if not (floor == true and solid ~= true and trans ~= true) or J.isWater(sq) then return false end
    local prober = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local ok, can = J.call(prober, "canStandAt", math.floor(x) + 0.5, math.floor(y) + 0.5, math.floor(tonumber(z) or 0))
    return not ok or can ~= false
end

-- The nearest tile someone can stand on within reach of (x, y) on floor z, the tile itself first, then ring by ring
-- (square rings: a corner is up to 1.4 x reach away); accept(x, y), when given, must say yes too; strict: see
-- J.standable. { x, y, z } at the tile's centre, or nil.
function J.nearestStandable(x, y, z, reach, accept, strict)
    z = math.floor(tonumber(z) or 0)
    local fx, fy = math.floor(x), math.floor(y)
    for r = 0, reach or 3 do
        local best, bestD
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local d = dx * dx + dy * dy
                    if (bestD == nil or d < bestD) and (accept == nil or accept(fx + dx, fy + dy)) and J.standable(fx + dx, fy + dy, z, strict) then
                        best, bestD = { x = fx + dx + 0.5, y = fy + dy + 0.5, z = z }, d
                    end
                end
            end
        end
        if best then return best end
    end
    return nil
end

-- Water on this square. B42 squares have no Is(): flags are read off the square's properties with has(), the way
-- vanilla and A-Life do (calling Is through J.call always failed, so no water was ever found).
function J.isWater(square)
    if square == nil or IsoFlagType == nil then return false end
    local _, props = J.call(square, "getProperties")
    local _, wet = J.call(props, "has", IsoFlagType.water)
    return wet == true
end

-- A farm plot on this square: a vanilla farming plant, plowed ground included (both are the farming system's global
-- objects; IsoGridSquare.hasFarmingPlant asks the server's or this client's copy, 42.21 jar). NPCs are zombie bodies, and
-- the engine tramples a plant under any zombie body (AlifeFixes guards the destroy itself); residents keep off them.
function J.hasPlant(square)
    if square == nil then return false end
    local ok, yes = J.call(square, "hasFarmingPlant")
    return ok and yes == true
end

-- The same by tile (nil square: not loaded here, no plant known).
function J.plantAt(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    return J.hasPlant(sq)
end

-- ---------------------------------------------------------------- walking routes (one floor, loaded squares)
-- Shared by Residents' door-first legs (Mover) and the full test's walking distances (FullTestWorld's W.passable and
-- W.flood call these). Map reads only.
J.floodCap = 6000   -- squares one fill takes at most (a box round a base and an NPC 20 tiles out is about 2000)
J.routeCap = 3000   -- squares one route search settles at most
J.steps4 = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- What lies between square a and its neighbour b, and the object there (read from the 42.21 jar):
--   "door"      a shut door (getDoorTo finds the door whatever its state; isDoorTo reads the square's doorN / doorW
--               flag, which only shut door sprites carry)
--   "opendoor"  an open door (isBlockedTo doesn't stop at one)
--   "window"    a window, open or shut, an empty frame, a player-built window, or anything hoppable that isn't a low
--               fence (getHoppableTo also answers a window frame)
--   "hop"       a low fence
--   "tall"      a tall fence (A-Life's NPCs can't climb one: ALifeDiagnostics "tallFence = unsupported_native_reroute";
--               in 42.21 isBlockedTo already stops it, from its collide flags, and getHoppableTo never answers one)
--   "wall"      anything else isBlockedTo stops (a wall, a shut window), a staircase's side or the drop past its top
--               step (stairWall below), or a square that can't be asked
--   "open"      nothing between them

-- Is the edge between square s and its neighbour o closed by a staircase on s? The steps are walked along the staircase
-- only: from the tile before the bottom step, step to step. Its sides, and the drop past its top step, are closed to the
-- engine's movement (IsoGridSquare.isStairsEdgeBlocked: the stairs' heights on the two sides of the edge differ), but
-- isBlockedTo knows nothing of that: of a staircase it stops only top step -> north / west, asked from the top step
-- (isStairBlockedTo), and the engine's stand test is true on a step (42.21 jar). So a route read the three step tiles as
-- ordinary ground and went into them from the side (review 2026-10-02: a leg ending on a step's centre at the lower
-- floor's height, which the engine reaches only by the foot and A-Life's arrival, which counts the height, never accepts).
local function stairWall(s, o)
    local _, steps = J.call(s, "HasStairs")
    if steps ~= true then return false end
    local _, sx = J.call(s, "getX")
    local _, sy = J.call(s, "getY")
    local _, ox = J.call(o, "getX")
    local _, oy = J.call(o, "getY")
    if not (tonumber(sx) and tonumber(sy) and tonumber(ox) and tonumber(oy)) then return true end   -- (can't tell: closed)
    local _, north = J.call(s, "HasStairsNorth")
    if north == true then
        if ox ~= sx then return true end
        local _, top = J.call(s, "HasStairTopNorth")
        return top == true and oy < sy
    end
    if oy ~= sy then return true end
    local _, top = J.call(s, "HasStairTopWest")
    return top == true and ox < sx
end

function J.edgeBetween(a, b)
    local _, door = J.call(a, "getDoorTo", b)
    if door ~= nil then
        local _, open = J.call(door, "IsOpen")
        return open == true and "opendoor" or "door", door
    end
    local _, shut = J.call(a, "isDoorTo", b)
    if shut == true then return "door", nil end
    -- (the objects first: Residents' route asks whether a window is harmless, J.harmlessWindow)
    local _, pane = J.call(a, "getWindowTo", b)
    if pane ~= nil then return "window", pane end
    local _, frame = J.call(a, "getWindowFrameTo", b)
    if frame ~= nil then return "window", frame end
    local _, built = J.call(a, "getWindowThumpableTo", b)
    if built ~= nil then return "window", built end
    local _, window = J.call(a, "isWindowTo", b)
    if window == true then return "window", nil end
    local _, hop = J.call(a, "getHoppableTo", b)
    if hop ~= nil then
        local _, tall = J.call(hop, "isTallHoppable")
        if tall == true then return "tall", hop end
        local _, low = J.call(hop, "isHoppable")
        if low == true then return "hop", hop end
        return "window", hop
    end
    local ok, blocked = J.call(a, "isBlockedTo", b)
    if not ok or blocked == true then return "wall", nil end
    if stairWall(a, b) or stairWall(b, a) then return "wall", nil end
    return "open", nil
end

-- Window passes: the windows of their own base a resident's door-first route decided to take because no door will do
-- (Residents' planner writes them, base protection reads them; features never call each other). A-Life 1.3.14 re-plans a
-- walk round a window it's refused at, by a door; letting residents at every harmless window of their own had the
-- pathfinder pick windows again, whose climb then timed out (the fifth Full test: "they are stuck at the window and not
-- going through door anymore"). An edge key is "x,y,z,N|W": the square and the side of it the window stands on.
J.windowPass = J.windowPass or {}   -- uid -> { [edge key] = untilMs }

-- The edge key between two neighbouring tiles (a step across it), or nil.
function J.edgeKeyBetween(ax, ay, bx, by, z)
    z = math.floor(tonumber(z) or 0)
    if ax == bx and math.abs(ay - by) == 1 then return ax .. "," .. math.max(ay, by) .. "," .. z .. ",N" end
    if ay == by and math.abs(ax - bx) == 1 then return math.max(ax, bx) .. "," .. ay .. "," .. z .. ",W" end
    return nil
end

-- Record the windows a planned route (J.route's tiles, walking order, cross = the edge kind stepped over) crosses.
function J.noteWindowPasses(uid, path, z, untilMs)
    if uid == nil or type(path) ~= "table" then return 0 end
    local n, mine = 0, nil
    for k = 2, #path do
        local p, q = path[k - 1], path[k]
        if q.cross == "window" then
            local key = J.edgeKeyBetween(p.x, p.y, q.x, q.y, z)
            if key ~= nil then
                mine = mine or J.windowPass[uid] or {}
                mine[key], n = untilMs, n + 1
            end
        end
    end
    if mine ~= nil then J.windowPass[uid] = mine end
    return n
end

-- May this resident take the window on this edge key now (their route planned it)?
function J.windowPassed(uid, key, now)
    local mine = uid and J.windowPass[uid]
    local untilMs = mine and key and mine[key]
    if untilMs == nil then return false end
    if (now or J.nowMs()) >= untilMs then
        mine[key] = nil
        if J.isEmpty(mine) then J.windowPass[uid] = nil end
        return false
    end
    return true
end

-- A window a resident may go through at their own base without breaking anything: an empty frame, or a window that
-- isn't barricaded and is open, already broken, or closed but not locked (A-Life opens it; one it can't open it smashes,
-- so never a locked one). Base protection lets these through A-Life's own-site rule; Residents' route takes one only
-- when no door will do. (Shared: features never call each other.)
function J.harmlessWindow(object)
    if J.isa(object, "IsoWindowFrame") then return true end
    if not J.isa(object, "IsoWindow") then return false end
    local function flag(method) local _, v = J.call(object, method) return v == true end
    if flag("isBarricaded") then return false end
    if flag("IsOpen") or flag("isSmashed") or flag("isGlassRemoved") then return true end
    return not flag("isLocked") and not flag("isPermaLocked")
end

-- Can someone step from square a to its neighbour b? A shut door only with opts.doors (an open one is open ground), a
-- window or an empty frame only with opts.windows, a low fence only with opts.hops, a tall fence or a wall never.
function J.passable(a, b, opts)
    opts = opts or {}
    local kind = J.edgeBetween(a, b)
    if kind == "open" or kind == "opendoor" then return true end
    if kind == "door" then return opts.doors == true end
    if kind == "window" then return opts.windows == true end
    if kind == "hop" then return opts.hops == true end
    return false
end

local function cellNow()
    if type(getCell) ~= "function" then return nil end
    local ok, cell = pcall(getCell)
    return ok and cell or nil
end

local function squareIn(cell, x, y, z)
    local _, sq = J.call(cell, "getGridSquare", x, y, z)
    return sq
end

-- Steps (4 ways, J.passable with opts) from (x, y) on floor z to every square it reaches inside box { x1, y1, x2, y2 }
-- that someone can stand on; a square that isn't loaded is a wall. opts.stand: a table shared between fills (standable
-- answers kept by "x,y"); opts.cap: squares at most (J.floodCap). Returns the steps by "x,y", and the squares in the
-- order reached ({ x, y, d }: nearest first, the same order every time).
function J.flood(x, y, z, box, opts)
    opts = opts or {}
    z = math.floor(tonumber(z) or 0)
    local cell, stand, cap = cellNow(), opts.stand or {}, opts.cap or J.floodCap
    local sx, sy = math.floor(x), math.floor(y)
    local dist, order = { [sx .. "," .. sy] = 0 }, { { x = sx, y = sy, d = 0 } }
    local head = 1
    while order[head] ~= nil and #order < cap do
        local p = order[head]
        head = head + 1
        local a = squareIn(cell, p.x, p.y, z)
        for _, s in ipairs(J.steps4) do
            local nx, ny = p.x + s[1], p.y + s[2]
            local k = nx .. "," .. ny
            if a ~= nil and dist[k] == nil and nx >= box.x1 and nx <= box.x2 and ny >= box.y1 and ny <= box.y2 then
                local b = squareIn(cell, nx, ny, z)
                if stand[k] == nil then stand[k] = b ~= nil and J.standable(nx, ny, z) end
                if b ~= nil and stand[k] and J.passable(a, b, opts) then
                    dist[k] = p.d + 1
                    order[#order + 1] = { x = nx, y = ny, d = p.d + 1 }
                end
            end
        end
    end
    return dist, order
end

-- J.route's open list: a binary heap, lowest f first; ties go to the one nearer the goal, then the one pushed first, so
-- a search takes the same way every time (no table.sort: the game's is an unstable quicksort).
local function heapLess(a, b)
    if a.f ~= b.f then return a.f < b.f end
    if a.h ~= b.h then return a.h < b.h end
    return a.seq < b.seq
end

local function heapPush(heap, node)
    local i = #heap + 1
    heap[i] = node
    while i > 1 do
        local p = math.floor(i / 2)
        if not heapLess(heap[i], heap[p]) then break end
        heap[i], heap[p] = heap[p], heap[i]
        i = p
    end
end

local function heapPop(heap)
    local n = #heap
    if n == 0 then return nil end
    local top = heap[1]
    heap[1] = heap[n]
    heap[n] = nil
    n = n - 1
    local i = 1
    while true do
        local l, r, m = 2 * i, 2 * i + 1, i
        if l <= n and heapLess(heap[l], heap[m]) then m = l end
        if r <= n and heapLess(heap[r], heap[m]) then m = r end
        if m == i then break end
        heap[i], heap[m] = heap[m], heap[i]
        i = m
    end
    return top
end

-- The cheapest way on one floor from tile `from` to tile `to` ({ x, y, z }): 4-way steps between loaded squares someone
-- can stand on (both ends count as standable), inside opts.box { x1, y1, x2, y2 } (default: both tiles + 10). A step
-- costs 1, plus opts.cost(kind, object, fromX, fromY, toX, toY, z) for the edge it crosses (J.edgeBetween; nil: never
-- this way); with no opts.cost, 0 over open ground and open doors and never anything else. opts.reverse searches from
-- `to` back to `from` (the cost is still asked in walking order): a `to` in a small pocket shows up at once. A*
-- (Manhattan distance: no step costs under 1), at most opts.cap squares (J.routeCap); opts.stand as in J.flood.
-- Returns the tiles in walking order ({ x, y, cross = the edge kind stepped over onto it; nil on the first }) and the
-- cost, or nil and why: "none" (everything reachable was searched), "cap" (stopped at the cap) or "unloaded" (an end
-- isn't loaded, or the search met a square in the box that isn't: the way could be through it, so never "none").
function J.route(from, to, opts)
    opts = opts or {}
    local z = math.floor(tonumber(from.z) or 0)
    local fx, fy, tx, ty = math.floor(from.x), math.floor(from.y), math.floor(to.x), math.floor(to.y)
    local cell = cellNow()
    if squareIn(cell, fx, fy, z) == nil or squareIn(cell, tx, ty, z) == nil then return nil, "unloaded" end
    local reverse = opts.reverse == true
    local sx, sy, gx, gy = fx, fy, tx, ty
    if reverse then sx, sy, gx, gy = tx, ty, fx, fy end
    local box = opts.box or { x1 = math.min(fx, tx) - 10, y1 = math.min(fy, ty) - 10, x2 = math.max(fx, tx) + 10, y2 = math.max(fy, ty) + 10 }
    local cap, cost, stand = opts.cap or J.routeCap, opts.cost, opts.stand or {}
    local startKey, goalKey = sx .. "," .. sy, gx .. "," .. gy
    local g, came, done = { [startKey] = 0 }, {}, {}
    local heap, seq, settled, gap = {}, 1, 0, false
    local h0 = math.abs(sx - gx) + math.abs(sy - gy)
    heapPush(heap, { x = sx, y = sy, k = startKey, g = 0, h = h0, f = h0, seq = seq })
    while true do
        local node = heapPop(heap)
        if node == nil then return nil, gap and "unloaded" or "none" end
        if not done[node.k] and node.g == g[node.k] then
            done[node.k] = true
            if node.k == goalKey then
                -- back from the goal to the start; via: the edge between a tile and the one it was reached from
                local tiles, k, x, y = {}, node.k, node.x, node.y
                while true do
                    local c = came[k]
                    tiles[#tiles + 1] = { x = x, y = y, via = c and c.kind or nil }
                    if c == nil then break end
                    k, x, y = c.k, c.x, c.y
                end
                local path = {}
                if reverse then   -- (already in walking order: from ... to)
                    for i = 1, #tiles do path[i] = { x = tiles[i].x, y = tiles[i].y, cross = i > 1 and tiles[i - 1].via or nil } end
                else
                    for i = #tiles, 1, -1 do path[#path + 1] = { x = tiles[i].x, y = tiles[i].y, cross = tiles[i].via } end
                end
                return path, node.g
            end
            settled = settled + 1
            if settled >= cap then return nil, "cap" end
            local a = squareIn(cell, node.x, node.y, z)
            for _, s in ipairs(J.steps4) do
                local nx, ny = node.x + s[1], node.y + s[2]
                local nk = nx .. "," .. ny
                if not done[nk] and nx >= box.x1 and nx <= box.x2 and ny >= box.y1 and ny <= box.y2 then
                    local b = squareIn(cell, nx, ny, z)
                    if b == nil then gap = true end
                    if b ~= nil and stand[nk] == nil then stand[nk] = nk == goalKey or J.standable(nx, ny, z) end
                    if b ~= nil and stand[nk] then
                        local kind, object = J.edgeBetween(a, b)
                        local extra
                        if cost == nil then extra = (kind == "open" or kind == "opendoor") and 0 or nil
                        elseif reverse then extra = cost(kind, object, nx, ny, node.x, node.y, z)
                        else extra = cost(kind, object, node.x, node.y, nx, ny, z) end
                        if extra ~= nil then
                            local ng = node.g + 1 + extra
                            if g[nk] == nil or ng < g[nk] then
                                g[nk], came[nk] = ng, { k = node.k, x = node.x, y = node.y, kind = kind }
                                seq = seq + 1
                                local h = math.abs(nx - gx) + math.abs(ny - gy)
                                heapPush(heap, { x = nx, y = ny, k = nk, g = ng, h = h, f = ng + h, seq = seq })
                            end
                        end
                    end
                end
            end
        end
    end
end

-- The staircases whose steps stand on floor z, their top step inside box { x1, y1, x2, y2 }, and whether every tile of
-- the box was loaded here (a staircase could be on one that isn't). A staircase is three tiles in a row on the lower
-- floor: bottom, middle, top, climbing north or west (vanilla's ISWoodenStairs: the bottom at the square, the middle and
-- the top 1 and 2 to the north or west of it), with no floor over any of them, and the landing on the floor above one
-- tile past the top (IsoGridSquare.hasFloorAtTopOfStairs: the square whose south or east neighbour has stairs below).
-- The top step is the square HasStairTopNorth / HasStairTopWest answers for (42.21 jar: object types stairsTN / stairsTW).
-- Each: { x, y, z (the top step's tile), north, foot = the tile before the bottom step on floor z, head = the landing on
-- floor z + 1 } (tile centres). Upstairs and in basements squares exist only where something is built, so "loaded" is
-- read off the ground floor.
function J.stairsIn(box, z)
    z = math.floor(tonumber(z) or 0)
    local cell = cellNow()
    local out, complete = {}, cell ~= nil
    for x = box.x1, box.x2 do
        for y = box.y1, box.y2 do
            local ground = squareIn(cell, x, y, 0)
            if ground == nil then complete = false end
            local sq = ground
            if z ~= 0 then sq = squareIn(cell, x, y, z) end
            if sq ~= nil then
                local _, north = J.call(sq, "HasStairTopNorth")
                local _, west = J.call(sq, "HasStairTopWest")
                if north == true then
                    out[#out + 1] = { x = x, y = y, z = z, north = true, foot = { x = x + 0.5, y = y + 3.5, z = z },
                        head = { x = x + 0.5, y = y - 0.5, z = z + 1 } }
                elseif west == true then
                    out[#out + 1] = { x = x, y = y, z = z, north = false, foot = { x = x + 3.5, y = y + 0.5, z = z },
                        head = { x = x - 0.5, y = y + 0.5, z = z + 1 } }
                end
            end
        end
    end
    return out, complete
end

-- Could A-Life bring someone stored at (x, y) on screen, as far as the loaded area goes? In single player A-Life holds a
-- stored NPC less than Population.edgeRespawn (20) tiles inside the loaded chunk window (about 120 tiles, chunk-aligned
-- round each local player: at most 34-43 tiles out along an axis). true when (x, y) is at least edgeRespawn + pad
-- inside, or there's no window. On a dedicated server the window is A-Life's own rows round each online player, from
-- each client's reported width (WindowReport). Also returns the edge.
-- Measured against the window as it will be once it has caught up with the players (J.windowLag).
function J.clearOfWindowEdge(x, y, now, pad)
    local P = ProjectALife and ProjectALife.Population
    if type(P) ~= "table" or type(P.windowEdge) ~= "function" or tonumber(x) == nil or tonumber(y) == nil then return true, nil end
    local lx, ly = J.windowLag()
    local ok, edge = pcall(P.windowEdge, { x = tonumber(x) - lx, y = tonumber(y) - ly, z = 0 }, now)
    if not ok or tonumber(edge) == nil then return true, nil end
    return tonumber(edge) >= (tonumber(P.edgeRespawn) or 20) + (tonumber(pad) or 2), tonumber(edge)
end

-- How far (tiles, x and y) the loaded window still has to move to catch up with the local players. The game moves a
-- player's chunk map to the chunk they stand in on its next updates (IsoChunkMap.ProcessChunkPos: a chunk per update
-- for a short hop, at once for a long one; before the time events and OnTick), so in the callback of a teleport
-- A-Life's window (Population.windowEdge) is still the old place's: a trader placed then read 37 tiles in, and 13 once
-- the map caught up; the next visit found no spot at all (the 2026-09-28 20:00 full test, whose teleports are the only
-- place this happens in play).
-- 0, 0 when caught up, for a driver (the map runs ahead of a vehicle on purpose), when local players disagree, or with
-- no chunk map (a server).
function J.windowLag()
    if type(isServer) == "function" and isServer() then return 0, 0 end
    if type(getSpecificPlayer) ~= "function" or type(getCell) ~= "function" then return 0, 0 end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return 0, 0 end
    local lx, ly
    for index = 0, 3 do
        local okP, player = pcall(getSpecificPlayer, index)
        if okP and player ~= nil then
            local _, map = J.call(cell, "getChunkMap", index)
            local _, x1 = J.call(map, "getWorldXMinTiles")
            local _, x2 = J.call(map, "getWorldXMaxTiles")
            local _, y1 = J.call(map, "getWorldYMinTiles")
            local _, y2 = J.call(map, "getWorldYMaxTiles")
            local _, px = J.call(player, "getX")
            local _, py = J.call(player, "getY")
            local _, vehicle = J.call(player, "getVehicle")
            x1, x2, y1, y2, px, py = tonumber(x1), tonumber(x2), tonumber(y1), tonumber(y2), tonumber(px), tonumber(py)
            if x1 and x2 and y1 and y2 and px and py and x2 > x1 and y2 > y1 then
                local dx, dy = 0, 0
                if vehicle == nil then   -- (centre chunk: min chunk + half the width in chunks, as the map works it out)
                    dx = (math.floor(px / 8) - (math.floor(x1 / 8) + math.floor((x2 - x1) / 16))) * 8
                    dy = (math.floor(py / 8) - (math.floor(y1 / 8) + math.floor((y2 - y1) / 16))) * 8
                end
                if lx == nil then lx, ly = dx, dy elseif lx ~= dx or ly ~= dy then return 0, 0 end
            end
        end
    end
    return lx or 0, ly or 0
end

-- ---------------------------------------------------------------- shutting a door behind NPCs
-- A-Life opens doors and never shuts them. DoorMarks (a marked door) and base protection (residents at their base) shut
-- the ones NPCs opened, with these. (Shared: features never call each other.)

-- A person: a player, or an A-Life NPC (a zombie shell to the engine, tagged in its mod data; a shell another client
-- runs may only carry the animation variable). "player", "npc" or nil.
function J.personKind(m)
    if J.isa(m, "IsoPlayer") then return "player" end
    local _, data = J.call(m, "getModData")
    if type(data) == "table" and data.ProjectALifeUID ~= nil then return "npc" end
    local _, uid = J.call(m, "GetVariable", "ALifeUID")
    if type(uid) == "string" and uid ~= "" then return "npc" end
    return nil
end

J.maxDoorLeaves = 8   -- a garage door's leaves read at most

-- Would a car or a solid square stop this door shutting? Vanilla's own refusal: IsoDoor.isDoubleDoorObstructed for a
-- double door, each leaf's isObstructed for a garage door (its own check is private), else the door's isObstructed.
function J.doorObstructed(door)
    local double, garage = -1, -1
    if IsoDoor ~= nil then
        pcall(function() double = tonumber(IsoDoor.getDoubleDoorIndex(door)) or -1 end)
        pcall(function() garage = tonumber(IsoDoor.getGarageDoorIndex(door)) or -1 end)
    end
    if double > -1 then
        local ok, yes = pcall(function() return IsoDoor.isDoubleDoorObstructed(door) end)
        return ok and yes == true
    elseif garage > -1 then
        local ok, leaf = pcall(function() return IsoDoor.getGarageDoorFirst(door) end)
        local n = 0
        while ok and leaf ~= nil and n < J.maxDoorLeaves do
            n = n + 1
            local _, yes = J.call(leaf, "isObstructed")
            if yes == true then return true end
            local current = leaf
            ok, leaf = pcall(function() return IsoDoor.getGarageDoorNext(current) end)
        end
        return false
    end
    local _, yes = J.call(door, "isObstructed")
    return yes == true
end

-- Is a doorway (the tiles x1..x2, y1..y2 on floor z) busy? true when anything at all stands in it, a player or an NPC
-- is within reach tiles of it, a player within playerReach (running for it), or a square there isn't loaded here
-- (can't tell; a square missing off the ground floor over loaded ground doesn't exist: upper floors and basements have
-- squares only where they're built).
function J.doorwayBusy(x1, y1, x2, y2, z, reach, playerReach)
    local okCell, cell = pcall(getCell)
    local r = math.max(reach, playerReach)
    for x = x1 - r, x2 + r do
        for y = y1 - r, y2 + r do
            local d = math.max(math.max(x1 - x, 0, x - x2), math.max(y1 - y, 0, y - y2))
            local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
            local okM, movers = J.call(sq, "getMovingObjects")
            local n = 0
            if okM then
                local _, size = J.call(movers, "size")
                n = tonumber(size) or 0
            else   -- (no square upstairs or in a basement over loaded ground: there's none, open air or earth, not unloaded)
                local _, ground = J.call(okCell and cell or nil, "getGridSquare", x, y, 0)
                if sq ~= nil or z == 0 or ground == nil then return true end
            end
            if d == 0 and n > 0 then return true end
            for i = 0, n - 1 do
                local _, m = J.call(movers, "get", i)
                local kind = J.personKind(m)
                if (kind ~= nil and d <= reach) or (kind == "player" and d <= playerReach) then return true end
            end
        end
    end
    return false
end

-- Shut a door the way A-Life opens one (a double or garage door as a group, else ToggleDoorSilent and settleLeaf, which
-- syncs it), so it reaches other players the same way. true when it was shut. J.shuttingDoor keeps our own toggle from
-- being taken for an NPC opening it: every toggleGroup / settleLeaf wrap that notes openings checks it.
local function shutNow(t, door, square)
    local okG, grouped = pcall(function() return type(t.toggleGroup) == "function" and t.toggleGroup(door) == true end)
    if okG and grouped then
        if type(t.doorSound) == "function" then pcall(t.doorSound, door, square) end
        return true
    end
    if not J.call(door, "ToggleDoorSilent") then return false end
    local home = square
    if type(t.settleLeaf) == "function" then
        local ok, h = pcall(t.settleLeaf, door, square)
        if ok and h ~= nil then home = h end
    end
    if type(t.doorSound) == "function" then pcall(t.doorSound, door, home) end
    return true
end

function J.shutDoor(door, square)
    local t = ProjectALife and ProjectALife.ObstacleTraversal
    if t == nil then return false end
    J.shuttingDoor = true
    local ok, shut = pcall(shutNow, t, door, square)
    J.shuttingDoor = nil
    return ok and shut == true
end

-- The icon width the game's sidebar uses for the Sidebar size option (ISEquippedItem's setTextureWidth): 48, 64, 80, 96
-- or 128; option 6 follows the font size.
function J.sidebarTextureWidth()
    local core = type(getCore) == "function" and getCore() or nil
    local _, size = J.call(core, "getOptionSidebarSize")
    if size == 6 then
        local _, font = J.call(core, "getOptionFontSizeReal")
        size = tonumber(font) and font - 1 or nil
    end
    return ({ [2] = 64, [3] = 80, [4] = 96, [5] = 128 })[size] or 48
end

-- Size for a button of ours in the left sidebar: the same as the game's own buttons
-- (they follow the Sidebar size option). Returns width, height, icon size.
function J.sidebarSize(panel)
    local button = panel and (panel.healthBtn or panel.invBtn or panel.searchBtn) or nil
    local _, w = J.call(button, "getWidth")
    local _, h = J.call(button, "getHeight")
    w, h = tonumber(w), tonumber(h)
    if w == nil or w <= 0 then
        w = J.sidebarTextureWidth()
        return w, w * 0.75, w
    end
    return w, h or w * 0.75, w
end

-- The left sidebar (ISEquippedItem) of player 0, or nil while there is none. The game builds a new one for every
-- character (OnPlayerDeath removes it, OnCreatePlayer makes the next) and when the Sidebar size option changes.
function J.sidebarPanel()
    local data = type(getPlayerData) == "function" and getPlayerData(0) or nil
    local panel = data and data.equipped
    if panel == nil or panel.addChild == nil then return nil end
    return panel
end

-- Adds an image button under the panel's buttons, sized like the game's, and grows the panel to hold it.
function J.sidebarAdd(panel, texture, target, onClick)
    local w, h, size = J.sidebarSize(panel)
    local y = panel:getHeight() + (size - h) + 2   -- square icons overhang the button like the game's
    local button = ISButton:new(0, y, w, h, "", target, onClick)
    button:initialise()
    button:instantiate()
    if texture then button:setImage(texture) end
    button:setDisplayBackground(false)
    button:forceImageSize(size, size)
    panel:addChild(button)
    panel:setHeight(y + h)
    -- Another UI mod can set the sidebar's height again afterwards (its own buttons only): ours then still draw below the
    -- panel, but the game only sends clicks inside it, so the button looks fine and does nothing. Checked once a frame.
    local basePrerender = button.prerender
    button.prerender = function(self)
        pcall(J.sidebarClear, panel, self)
        pcall(J.sidebarKeep, panel, self)
        if basePrerender then basePrerender(self) end
    end
    return button
end

-- Moves a button of ours below every other one when another mod's button sits on top of it (one that places itself at
-- a fixed spot or by its own count, e.g. PlayerStatsPlus's leaderboard), so both can be clicked. Returns true when it
-- moved. Only an overlap moves it, so two of ours never chase each other down the bar. Only button-sized children
-- count (more than 3 of our heights is a backdrop or a panel some mod laid over the bar, which would push ours below it
-- for nothing, every frame if it follows the bar's height), and only those beside it (a flyout to the right doesn't).
-- A button moves at most J.sidebarClearMoves times: a mod that keeps re-placing its own at the bar's foot would
-- otherwise walk both down the screen, the bar growing after them.
J.sidebarClearMoves = 8
function J.sidebarClear(panel, button)
    if (tonumber(button.jimmyClearMoves) or 0) >= J.sidebarClearMoves then return false end
    local children = type(panel.children) == "table" and panel.children or {}
    local _, y = J.call(button, "getY")
    local _, h = J.call(button, "getHeight")
    local _, x = J.call(button, "getX")
    local _, w = J.call(button, "getWidth")
    y, h, x, w = tonumber(y), tonumber(h), tonumber(x), tonumber(w)
    if y == nil or h == nil then return false end
    local overlap, lowest = false, nil
    for _, child in pairs(children) do
        if child ~= button then
            local _, visible = J.call(child, "isVisible")
            local _, cy = J.call(child, "getY")
            local _, ch = J.call(child, "getHeight")
            cy, ch = tonumber(cy), tonumber(ch)
            if visible ~= false and cy ~= nil and ch ~= nil and ch > 0 and ch <= h * 3 then
                if cy < y + h and cy + ch > y then
                    local _, cx = J.call(child, "getX")
                    local _, cw = J.call(child, "getWidth")
                    cx, cw = tonumber(cx), tonumber(cw)
                    if x == nil or w == nil or cx == nil or cw == nil or (cx < x + w and cx + cw > x) then overlap = true end
                end
                if lowest == nil or cy + ch > lowest then lowest = cy + ch end
            end
        end
    end
    if not overlap or lowest == nil then return false end
    local _, _, size = J.sidebarSize(panel)
    J.call(button, "setY", lowest + math.max(0, (tonumber(size) or h) - h) + 2)
    button.jimmyClearMoves = (tonumber(button.jimmyClearMoves) or 0) + 1
    return true
end

-- Grows the sidebar back over a button of ours when something shrank it. Returns true when it had to.
function J.sidebarKeep(panel, button)
    local _, y = J.call(button, "getY")
    local _, h = J.call(button, "getHeight")
    local _, now = J.call(panel, "getHeight")
    y, h, now = tonumber(y), tonumber(h), tonumber(now)
    if y == nil or h == nil or now == nil or now >= y + h then return false end
    J.call(panel, "setHeight", y + h)
    return true
end

-- Runs attach() until it reports done (true: added, or nothing to show), once a tick for up to 600 ticks, from the
-- start of the game and again for each new character of player 0; and once a game minute, which catches a sidebar the
-- Sidebar size option rebuilt. attach() keeps the panel it added its button to and adds it again to a different one.
function J.onSidebar(attach)
    if Events == nil or Events.OnTick == nil then return end
    local tries = 0
    local function attempt()
        tries = tries + 1
        local ok, done = pcall(attach)
        if (ok and done) or tries > 600 then Events.OnTick.Remove(attempt) end
    end
    local function start()
        tries = 0
        Events.OnTick.Remove(attempt)
        Events.OnTick.Add(attempt)
    end
    if Events.OnGameStart then Events.OnGameStart.Add(start) end
    if Events.OnCreatePlayer then
        Events.OnCreatePlayer.Add(function(playerNum) if playerNum == nil or playerNum == 0 then start() end end)
    end
    if Events.EveryOneMinute then Events.EveryOneMinute.Add(function() pcall(attach) end) end
end

-- Lowercase words joined by "_" (ids made from names and player keys).
function J.slug(text)
    local s = string.lower(tostring(text or "")):gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", "")
    return string.sub(s ~= "" and s or "x", 1, 40)
end

-- The A-Life faction our residents join for a player (jimmy_pp_<key>) or their vanilla
-- faction (jimmy_pf_<name>). Residents/Adopt.lua makes them; Standing leaves them alone.
function J.ownFactionIds(key, vanillaFaction)
    local out = {}
    if key ~= nil then out[#out + 1] = "jimmy_pp_" .. J.slug(key) end
    if vanillaFaction ~= nil then out[#out + 1] = "jimmy_pf_" .. J.slug(vanillaFaction) end
    return out
end

function J.isMultiplayer()
    return (type(isClient) == "function" and isClient()) or (type(isServer) == "function" and isServer())
end

function J.nowMs()
    local ok, value = pcall(getTimestampMs)
    return ok and tonumber(value) or 0
end

-- a mod b the Lua 5.1 way (floored: the result has b's sign). The game's Kahlua truncates instead
-- (v1 - (int)(v1 / v2) * v2, from the jar), so a negative a gives a negative result in game while LuaJIT (the tests)
-- floors. Use this whenever a can be negative.
function J.mod(a, b) return a - math.floor(a / b) * b end

function J.worldHours()
    local ok, hours = pcall(function() return getGameTime():getWorldAgeHours() end)
    return ok and tonumber(hours) or 0
end

-- Is this A-Life faction past its season at world hour `hours` (now if nil)? A-Life 1.3.14 gives catalog factions a
-- firstDay / lastDay (FactionSpawnRules.inSeason) and refuses their natural spawns outside it. False when unknown.
function J.outOfSeason(factionId, hours)
    local rules, catalog = ProjectALife and ProjectALife.FactionSpawnRules, ProjectALife and ProjectALife.Catalog
    if factionId == nil or rules == nil or catalog == nil or type(rules.inSeason) ~= "function"
            or type(catalog.faction) ~= "function" then return false end
    local okF, faction = pcall(catalog.faction, factionId)
    if not okF or type(faction) ~= "table" then return false end
    local ok, inSeason = pcall(rules.inSeason, faction, (tonumber(hours) or J.worldHours()) / 24)
    return ok and inSeason == false
end

-- The hour of the day on the game clock (0 to under 24, with the minutes as a fraction), or nil.
-- The clock's hour at world hour 0: world hours count from the world's start (its start time, 9 o'clock by default, or
-- wherever an admin set the clock), so the hour of the day at world hour h is J.mod(h + J.clockOffset(), 24). 0 when the
-- clock can't be read.
function J.clockOffset()
    local tod = J.timeOfDay()
    if tod == nil then return 0 end
    local off = J.mod(tod - J.mod(J.worldHours(), 24), 24)
    return math.floor(off * 100 + 0.5) / 100
end

function J.timeOfDay()
    if type(getGameTime) ~= "function" then return nil end
    local ok, gt = pcall(getGameTime)
    local okT, t = J.call(ok and gt or nil, "getTimeOfDay")
    return okT and tonumber(t) or nil
end

-- Is hour (0 to under 24) in [from, to) on the clock, across midnight when to <= from (22-6)? from == to: all day.
-- J.mod, not %: the game's % truncates, so an hour before `from` went negative and read as inside.
function J.inHours(hour, from, to)
    local span = J.mod(to - from, 24)
    if span == 0 then return true end
    return J.mod(hour - from, 24) < span
end

-- A player's username, or nil.
function J.username(player)
    if type(player) == "string" then return player end
    local ok, name = J.call(player, "getUsername")
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- Is this someone a person plays: not an NPC's body (A-Life's NPCs are IsoPlayers too) nor an animal? A-Life 1.5's own
-- answer (Reputation.human) where it has one, else the game's checks.
function J.humanPlayer(player)
    if player == nil or type(player) == "string" then return false end
    local reputation = ProjectALife and ProjectALife.Reputation
    if reputation ~= nil and type(reputation.human) == "function" then
        local ok, human = pcall(reputation.human, player)
        if ok then return human == true end
    end
    local _, animal = J.call(player, "isAnimal")
    if animal == true or J.isa(player, "IsoAnimal") then return false end
    local _, npc = J.call(player, "isNpc")
    return npc ~= true
end

-- The key A-Life files grudges and reputation under: the username in MP,
-- "sp:<n>" in single player (Reputation.playerKey). Where A-Life gives none (1.5 refuses NPCs and animals; on an MP
-- client its server Lua is missing) the username stands in, for a person only.
function J.playerKey(player)
    if type(player) == "string" then return player end
    local reputation = ProjectALife and ProjectALife.Reputation
    if reputation ~= nil and type(reputation.playerKey) == "function" then
        local ok, key = pcall(reputation.playerKey, player)
        if ok and type(key) == "string" and key ~= "" then return key end
    end
    if not J.humanPlayer(player) then return nil end
    return J.username(player)
end

-- The online player with this key (MP: the online list; single player and split screen: the local players), or nil.
function J.playerByKey(key)
    if key == nil then return nil end
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(players, "size")
    if okSize and (tonumber(size) or 0) > 0 then
        for i = 0, size - 1 do
            local p = players:get(i)
            if p ~= nil and J.playerKey(p) == key then return p end
        end
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p ~= nil and J.playerKey(p) == key then return p end
        end
    end
    return nil
end

-- Why an NPC may force its way into somewhere: "raid" (a raid party, an assault or manhunt, or fighting a player),
-- "loot" (scavenging: A-Life's loot run or plan), or nil. Shared by Breaching and base protection. Fields checked
-- against A-Life (0.4.1): a spawn's memory.encounter is overwritten in the same table (encounterKind is the one set);
-- hostileOverride also marks outpost garrisons, so it isn't a motive; Support backups use adminMode "assault" too.
J.raidEncounters = { "raid", "fullscale_raid", "assassination" }

-- Is this NPC on A-Life's scavenging programme (as A-Life's own Travel module checks before trusting lootPhase)?
function J.scavengingMode(actor)
    local programs, catalog = ProjectALife and ProjectALife.Programs, ProjectALife and ProjectALife.Catalog
    if programs == nil or type(programs.mode) ~= "function" then return true end
    local okF, faction = false, nil
    if catalog and type(catalog.faction) == "function" then okF, faction = pcall(catalog.faction, actor.factionId) end
    local program = okF and type(faction) == "table" and type(faction.spawn) == "table" and string.lower(tostring(faction.spawn.program or "patrol")) or "patrol"
    local ok, mode = pcall(programs.mode, actor, program)
    return ok and mode == "scavenge"
end
J.raidModes = { assault = true, full_raid = true, manhunt = true }
function J.breachMotive(actor)
    if type(actor) ~= "table" then return nil end
    local m = type(actor.memory) == "table" and actor.memory or {}
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and actor.uid and decisions.states[actor.uid] or nil
    local encounter = string.lower(tostring(m.encounterKind or m.encounter or ""))
    for _, kind in ipairs(J.raidEncounters) do
        if string.sub(encounter, 1, #kind) == kind then return "raid" end
    end
    local backup = m.supportRole == "backup" or m.supportForGroupId ~= nil
    local mode = string.lower(tostring(m.adminMode or m.behavior or ""))
    if J.raidModes[mode] and not backup then return "raid" end
    if type(state) == "table" and state.kind == "combat" and state.threatKind == "player" then return "raid" end
    -- (A-Life only pursues players with these; combatTargetKind is never cleared, so it can't tell)
    if type(state) == "table" and (state.intent == "hunt_nearby" or state.intent == "manhunt_player") then return "raid" end
    if m.lootPhase ~= nil and J.scavengingMode(actor) then return "loot" end   -- a stale lootPhase alone doesn't count
    if type(state) == "table" and (state.kind == "scavenging" or state.intent == "collect_supplies"
        or state.intent == "search_container" or state.intent == "scavenge") then return "loot" end
    local scavenging = ProjectALife and ProjectALife.Scavenging
    local active = scavenging and type(scavenging.activeByActor) == "table" and scavenging.activeByActor or nil   -- keyed uid:generation
    if active and actor.uid then
        if active[tostring(actor.uid) .. ":" .. tostring(actor.generation)] ~= nil then return "loot" end
        for _, plan in pairs(active) do if type(plan) == "table" and plan.uid == actor.uid then return "loot" end end
    end
    return nil
end

-- Two players on the same side: the same player, or (multiplayer) members of the same vanilla faction.
-- A captive who surrendered to one of them obeys them all.
function J.sameSide(keyA, keyB)
    if keyA == nil or keyB == nil then return false end
    if keyA == keyB then return true end
    if not J.isMultiplayer() or Faction == nil or type(Faction.getPlayerFaction) ~= "function" then return false end
    local a = J.factionOfKey(keyA)
    return a ~= nil and a == J.factionOfKey(keyB)
end

-- The vanilla faction a player key belongs to (online or not), or nil.
function J.factionOfKey(key)
    if key == nil or Faction == nil or type(Faction.getPlayerFaction) ~= "function" then return nil end
    local player
    if type(getPlayerFromUsername) == "function" then
        local ok, p = pcall(getPlayerFromUsername, key)
        if ok then player = p end
    end
    local ok, faction = pcall(Faction.getPlayerFaction, player or key)
    local _, name = J.call(ok and faction or nil, "getName")
    return type(name) == "string" and name ~= "" and name or nil
end

-- Admin check, mirroring A-Life's DebugService: exact "admin" in MP, anyone in SP.
-- The game's own PvP safety for this player, in multiplayer with the server's SafetySystem on: true / false; nil where the
-- game has none (single player, SafetySystem off). NpcSafety (hits on your people) and HostileFaction (never a target with
-- it on) both go by it.
function J.gameSafetyOn(player)
    if not J.isMultiplayer() then return nil end
    local okOpt, system = pcall(function() return getServerOptions():getBoolean("SafetySystem") end)
    if not okOpt or system ~= true then return nil end
    local _, safety = J.call(player, "getSafety")
    local _, on = J.call(safety, "isEnabled")
    return on == true
end

function J.isAdminPlayer(player)
    if not J.isMultiplayer() then return true end
    local ok, level = pcall(function() return player:getAccessLevel() end)
    return ok and string.lower(tostring(level or "")) == "admin"
end

-- Who sees the Debug (admin) entries of the right-click menu: admins in multiplayer; in single player (where everyone
-- counts as admin) only a -debug game, a world with the sandbox option Debug_Menu or Scenario_Allow ticked, or a save
-- named with the word "test". Mods that turn the right-click menu into one flat list showed ~40 debug lines to everyone.
-- A save name counts as a test world when "test" or "tests" stands as a word of its own ("ALJ test", "test_2", "Tests"),
-- not inside another word ("Latest run", "Greatest Base", "Contest"). Spelled with [^%a] around a padded name rather
-- than the %f frontier, which Lua 5.1 never documented.
function J.isTestSaveName(name)
    if type(name) ~= "string" then return false end
    return string.find(" " .. string.lower(name) .. " ", "[^%a]tests?[^%a]") ~= nil
end

function J.debugMenuAllowed(player)
    if J.isMultiplayer() then return J.isAdminPlayer(player) end
    if type(isDebugEnabled) == "function" and select(2, pcall(isDebugEnabled)) == true then return true end
    if J.opt("Debug_Menu", false) == true or J.opt("Scenario_Allow", false) == true then return true end
    local ok, world = pcall(function() return getWorld() end)
    local _, name = J.call(ok and world or nil, "getWorld")
    return J.isTestSaveName(name)
end

-- A-Life hooks hand us either an actor record or the NPC's zombie shell.
function J.recordOf(actor)
    if type(actor) == "table" then return actor end
    local policy = ProjectALife and ProjectALife.DoorPolicy
    if actor == nil or policy == nil or type(policy.actorOf) ~= "function" then return nil end
    local ok, record = pcall(policy.actorOf, actor)
    return ok and record or nil
end

-- ---------------------------------------------------------------- guns we hand out (A-Life 1.3.14)
-- A-Life bars guns for an NPC whose profile lists none (Weapons.firearmsAllowed / barred): anything that takes ammo and
-- isn't tagged "melee" is never drawn (select drops it, current and bestReloadableRanged skip it). The hydrator stamps
-- the shell from the profile as it spawns (modData ProjectALifeFirearmsAuthored, read before the shell variable), from
-- the plan's firearmsAuthored. A gun we put in their hands on screen needs the stamp too: true when set. (Their next
-- spawn goes by the plan: ArmedGuards, Residents.)
function J.allowFirearms(shell)
    local ok, data = J.call(shell, "getModData")
    if not ok or type(data) ~= "table" then return false end
    data.ProjectALifeFirearmsAuthored = true
    return true
end

-- The mod data key of A-Life's spare rounds that go with a weapon on a body (data: the body's mod data): the slot of that
-- weapon, as A-Life tells it (its magEquippedSlot): the body's mark, else the item's. A-Life keeps spare rounds by slot,
-- not by gun, so a pistol in the secondary slot reads ProjectALifeSecondaryAmmoUnits.
function J.reserveKey(data, item)
    local _, itemData = J.call(item, "getModData")
    local secondary = (type(data) == "table" and data.ProjectALifeEquippedSlot == "secondary")
        or (type(itemData) == "table" and itemData.ProjectALifeWeaponSlot == "secondary")
    return secondary and "ProjectALifeSecondaryAmmoUnits" or "ProjectALifePrimaryAmmoUnits"
end

-- Does this item type take ammo (what A-Life bars)? true / false, or nil when it can't be told here (no such item).
-- Cached per type.
J.firearmTypes = J.firearmTypes or {}
function J.isFirearmType(fullType)
    if type(fullType) ~= "string" or fullType == "" then return nil end
    local known = J.firearmTypes[fullType]
    if known ~= nil then return known end
    if type(instanceItem) ~= "function" then return nil end
    local ok, item = pcall(instanceItem, fullType)
    if not ok or item == nil then return nil end
    local okAmmo, ammo = J.call(item, "getMaxAmmo")
    local okRanged, ranged = J.call(item, "isRanged")
    if not okAmmo and not okRanged then return nil end
    local yes = (okAmmo and (tonumber(ammo) or 0) > 0) or (okRanged and ranged == true) or false
    J.firearmTypes[fullType] = yes
    return yes
end

-- ---------------------------------------------------------------- revenge (A-Life 1.3.14)
-- The player an A-Life squad is out for revenge on (its task, set by Revenge's execute and read by
-- RenderProtocol.memoryFor), or nil.
function J.revengeTarget(squad)
    local task = type(squad) == "table" and type(squad.task) == "table" and squad.task or nil
    return task ~= nil and task.kind == "revenge" and type(task.playerKey) == "string" and task.playerKey or nil
end

-- A grudge against a player in an NPC's memory, A-Life's own kind: Relations.hostileToPlayer honours it before any
-- faction status, and a revenge squad only chases its target while that says hostile (Programs.grudgeStands). A-Life
-- carries grudges to the machine running the NPC and merges them on its reports. true when set.
function J.grudge(memory, key)
    if type(memory) ~= "table" or type(key) ~= "string" then return false end
    memory.hostileToPlayerKeys = type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys or {}
    memory.hostileToPlayerKeys[key] = true
    return true
end

-- ---------------------------------------------------------------- records made again under their own uid
-- A-Life names every spawn it asks for after the record and the generation it's about to get ("proximity:spawn:<uid>:<n>",
-- Population.tick) and its spawn service remembers each one for the session (SpawnService.pending, then settled: the last
-- 256). Asked again under a remembered name from another spot it answers spawn_operation_conflict, from the same spot it
-- hands the old request back; either way nobody spawns, and Population only backs off and tries again. ActorRegistry.create
-- starts every record at generation 0, so someone removed and made again under their uid (a party home from a mission,
-- an expedition back at its outpost, a trader made again) asked for generations they had already used, and never came on
-- again until A-Life forgot them (a restart): the fifth Full test's Station Captain.

-- The highest generation A-Life's spawn service remembers a spawn of uid for this session (0: none).
function J.spawnedGeneration(uid)
    local service = ProjectALife and ProjectALife.SpawnService
    if type(uid) ~= "string" or type(service) ~= "table" then return 0 end
    local best = 0
    for _, field in ipairs({ "pending", "settled" }) do
        for _, request in pairs(type(service[field]) == "table" and service[field] or {}) do
            local generation = type(request) == "table" and request.uid == uid and tonumber(request.generation) or nil
            if generation ~= nil and generation > best then best = generation end
        end
    end
    return best
end

-- Would A-Life's next spawn of this record be one its spawn service already made (the name it asks under is remembered)?
function J.spawnRemembered(record)
    local service = ProjectALife and ProjectALife.SpawnService
    if type(record) ~= "table" or type(record.uid) ~= "string" or type(service) ~= "table" then return false end
    local name = "proximity:spawn:" .. record.uid .. ":" .. ((tonumber(record.generation) or 0) + 1)   -- (built as Population builds it)
    return (type(service.pending) == "table" and service.pending[name] ~= nil)
        or (type(service.settled) == "table" and service.settled[name] ~= nil)
end

-- ActorRegistry.create(spec) for a record made again under its own uid, then put back at the generation it had:
-- generation (the record's as it was removed), or the highest A-Life's spawn service remembers for the uid, whichever is
-- higher. Returns what create returns (the record, or nil and why); a record whose generation couldn't be set is still
-- made (logged).
function J.createActor(spec, generation)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if type(actors) ~= "table" or type(actors.create) ~= "function" or type(spec) ~= "table" then return nil, "unavailable" end
    local record, why = actors.create(spec)
    if type(record) ~= "table" then return record, why end
    local want = math.max(math.floor(tonumber(generation) or 0), J.spawnedGeneration(record.uid))
    if want <= (tonumber(record.generation) or 0) or type(actors.update) ~= "function" then return record, why end
    local ok, done = pcall(actors.update, record.uid, record.revision, function(r) r.generation = want end)
    if ok and type(done) == "table" then return done, why end
    J.log(string.format("couldn't give %s back generation %d (A-Life may not bring them on until a restart)", tostring(record.uid), want))
    return record, why
end

-- "ProjectALife.SpawnPolicy" -> the table, or nil.
function J.resolve(path)
    local node = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(node) ~= "table" then return nil end
        node = node[part]
    end
    return node
end

-- Replace owner[key] with make(current). Several features may wrap the same
-- function: each wraps whatever is there, so they chain. Idempotent per
-- feature+path. Returns true when the hook is in place; records a missing
-- target against the feature.
function J.wrap(feature, ownerPath, key, make)
    local id = feature .. ":" .. ownerPath .. "." .. key
    if J.wrapped[id] then return true end
    local owner = J.resolve(ownerPath)
    if type(owner) ~= "table" or type(owner[key]) ~= "function" then
        J.status[feature] = "missing " .. id
        J.log("feature " .. feature .. " disabled: " .. ownerPath .. "." .. key .. " not found")
        return false
    end
    local original = owner[key]
    owner[key] = make(original)
    J.wrapped[id] = original
    return true
end

-- ---------------------------------------------------------------- the A-Life we need
-- We support the newest A-Life only (docs/tuning.md "A-Life version"): J.alifeMin is the oldest release checked against
-- this build, raised whenever a new one is reviewed (scripts/check_alife.py). An older one gets a notice when the game
-- starts (client/.../Services/AlifeVersion.lua) and a log line; nothing is switched off for it.
J.alifeMin = "1.5.2"

-- The A-Life version installed (its mod.info), or nil.
function J.alifeVersion()
    if type(getModInfoByID) ~= "function" then return nil end
    local ok, info = pcall(getModInfoByID, "ProjectALifeNPCs")
    local okV, v = J.call(ok and info or nil, "getModVersion")
    if okV and v ~= nil and tostring(v) ~= "" then return tostring(v) end
    return nil
end

-- Is version text `have` at least `want`? Compared number by number ("1.4.10" after "1.4.9"); a missing part is 0.
-- nil when `have` has no number to read.
function J.versionAtLeast(have, want)
    local function parts(text)
        local out = {}
        for n in string.gmatch(tostring(text or ""), "%d+") do out[#out + 1] = tonumber(n) end
        return out
    end
    local a, b = parts(have), parts(want)
    if #a == 0 then return nil end
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x > y end
    end
    return true
end

-- The installed A-Life is older than we support: true, its version. false when it's new enough or can't be read.
function J.alifeTooOld()
    local v = J.alifeVersion()
    return J.versionAtLeast(v, J.alifeMin) == false, v
end

-- ---------------------------------------------------------------- A-Life's own wounds
-- A-Life's own wounds and turning running. Its sandbox Combat_Wounds = false switches Health off
-- (Health.configure{enabled = false}): Health.tick then returns at once, and Health.turning goes with it, while bites
-- still infect (Sim.infect). There our wound core and our death at the turn take over again. Read live: Health.enabled
-- where Health is loaded (it is server Lua, so SP and the server), else the sandbox option it is set from (MP clients).
function J.alifeWoundsOn()
    local health = ProjectALife and ProjectALife.Health
    if type(health) == "table" and health.enabled ~= nil then return health.enabled ~= false end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    return not (type(vars) == "table" and vars.Combat_Wounds == false)
end

-- ---------------------------------------------------------------- strangers
-- A-Life's talk window, wound panel and door peek call an NPC "Stranger" until they've told this player their name
-- (memory.introducedTo[player key], set on the server when they introduce themselves: Names.knows), whatever its sandbox
-- Talk_MysteryMode says; mystery mode (its default) only hides their faction, rank, mood and standing as well. Our tags,
-- menus and windows follow it, except for our own residents and the player's own faction's people (always named).
function J.mysteryMode()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    return not (type(vars) == "table" and vars.Talk_MysteryMode == false)
end

-- One of this player's own people: in the A-Life faction our residents join for them or for their vanilla faction.
function J.isOwnPerson(record, player)
    local factionId = type(record) == "table" and record.factionId or nil
    local key = player ~= nil and J.playerKey(player) or nil
    if factionId == nil or key == nil then return false end
    for _, id in ipairs(J.ownFactionIds(key, J.isMultiplayer() and J.factionOfKey(key) or nil)) do
        if id == factionId then return true end
    end
    return false
end

-- On this player's side for good: one of their own people (J.isOwnPerson), or following them or waiting for them on our
-- order (Friendlies' follow / wait, an escort; not a captive's hold) or on A-Life's own "follow me". player: the
-- player or their key.
function J.isOwnSide(record, player, nowMs)
    if type(record) ~= "table" or player == nil then return false end
    local key = J.playerKey(player)
    if key == nil then return false end
    if J.isOwnPerson(record, key) then return true end
    local memory = type(record.memory) == "table" and record.memory or {}
    local o = memory.jimmyOrder
    if type(o) == "table" and (o.kind == "follow" or o.kind == "hold") and o.source ~= "surrender"
            and J.worldHours() < (tonumber(o.untilHours) or 0) and J.sameSide(o.player, key) then
        return true
    end
    local held = J.alifeOrderOf(memory, nowMs)
    return held ~= nil and held.kind == "follow" and J.sameSide(held.playerKey, key)
end

-- Did one of this player's people (resident or ally, uid) strike first in the fight this record's group is in, within
-- FirstStrike's window? Then the group is defending itself against that person. False for the player's own blow or aim,
-- for another of their residents, wherever the strike record isn't kept (an MP client) and with the feature off.
function J.playerSideStarted(record, player, residentUid)
    local strike = J.FirstStrike
    if type(strike) ~= "table" or type(strike.struckBy) ~= "function" or not J.enabled("first_strike") then return false end
    local key = J.playerKey(player)
    if key == nil or type(record) ~= "table" or residentUid == nil then return false end
    local ok, yes = pcall(strike.struckBy, key, record, residentUid)
    return ok and yes == true
end

-- Introductions this machine heard of from the server (MP: the "introduced" command, Relay's Names.markIntroduced
-- hook), uid -> { [player key] = true }. A client's copy of introducedTo only changes when the record reaches it again,
-- so without these an NPC who just told you their name stayed a Stranger in our tags. Session only.
J.introducedHere = J.introducedHere or {}
function J.noteIntroduced(uid, key)
    if uid == nil or key == nil then return false end
    local told = J.introducedHere[tostring(uid)] or {}
    told[tostring(key)] = true
    J.introducedHere[tostring(uid)] = told
    return true
end

-- Is this NPC a stranger to this player (name hidden; with mystery mode on, faction too)?
function J.strangerTo(record, player)
    if type(record) ~= "table" or player == nil or J.isOwnPerson(record, player) then return false end
    local names = ProjectALife and ProjectALife.Names
    if type(names) ~= "table" or type(names.knows) ~= "function" then return false end
    local key = J.playerKey(player)
    local ok, known = pcall(names.knows, record, key)
    if ok and known == true then return false end
    local told = record.uid ~= nil and J.introducedHere[tostring(record.uid)] or nil
    return not (told ~= nil and key ~= nil and told[tostring(key)] == true)
end

-- The word A-Life shows for one (its own text, so it reads the same in every language).
function J.strangerText()
    local text = ProjectALife and ProjectALife.Text
    if type(text) == "table" and type(text.ui) == "function" then
        local ok, word = pcall(text.ui, "Stranger")
        if ok and type(word) == "string" and word ~= "" then return word end
    end
    return J.t("IGUI_ALJ_Common_Stranger")
end

-- An NPC's name as this player may see it: J.strangerText() for a stranger, else J.nameOf. Returns the name, whether
-- it's hidden, and whether their faction is too (a stranger with mystery mode on).
function J.shownName(record, player, fallback)
    if J.strangerTo(record, player) then return J.strangerText(), true, J.mysteryMode() end
    return J.nameOf(record, fallback), false, false
end

-- For a name the server puts in a notice (J.notice): a stranger goes as J.STRANGER, which each player's game turns
-- into A-Life's word (J.noticeArg).
J.STRANGER = { stranger = true }
function J.nameArg(record, player, fallback)
    if J.strangerTo(record, player) then return J.STRANGER end
    return (J.shownName(record, player, fallback))
end
function J.noticeArg(value)
    if type(value) == "table" and value.stranger == true then return J.strangerText() end
    if type(value) == "table" then return J.shown(value) end   -- (a keyed text inside the arguments: J.keyed)
    return value
end

-- ---------------------------------------------------------------- one name per person
-- A-Life gives every record a person name (memory.personName, with personFirst / personLast: Names.assign draws one
-- for a record that has none), which its talk window and panels show. Ours is memory.name. For our residents and anyone
-- we name, the two are kept the same: a name of ours (the one the player knows) goes into A-Life's, else A-Life's becomes
-- ours, which then travels with them wherever A-Life or we carry a squad member's name.
J.names = { metrics = { pushed = 0, adopted = 0, creator = 0 } }

local function nameText(value)
    return type(value) == "string" and value ~= "" and value or nil
end

-- A name split as A-Life splits one (Names.split: the first word, and the rest). A name with a nickname, as A-Life
-- composes one (Bob "Red" Smith, Names.compose), splits round it: Bob and Smith (Names.split would clean the quotes off
-- and give "Red Smith" as the last name).
function J.splitName(text)
    local first, nick, last = string.match(tostring(text), '^%s*(%S+)%s+"([^"]*)"%s*(.-)%s*$')
    if first ~= nil and nick ~= nil then return first, last or "" end
    local names = ProjectALife and ProjectALife.Names
    if type(names) == "table" and type(names.split) == "function" then
        local ok, first, last = pcall(names.split, text)
        if ok and first ~= nil then return first, last end
    end
    local rest
    first, rest = string.match(tostring(text), "^(%S+)%s+(.+)$")
    if first == nil then return tostring(text), "" end
    return first, rest
end

-- The name an NPC's NPC Creation preset gives them, or nil (a random name: A-Life's draw stands). The
-- preset is the one they came from: a resident's original (memory.jimmyResident.originalProfile; their profile now is our
-- frozen copy), else profileId. Its "NPC name" set to "Set name" (general.nameMode "fixed") gives its fixedName. A custom
-- preset (A-Life's CustomProfiles) with no name setting at all gives its Display name (general.name), which was the NPC's
-- name before 1.4; sandbox Names_CreatorDisplayName off, or a "Random male / female name" setting, leaves those to A-Life.
-- A-Life's own presets are labels ("Faction - Title"), never names, and so is a custom one still called that way or by
-- the Creator's default. Either way the name read is the preset's now, so a preset renamed later renames its people.
J.names.customDefault = "Custom NPC"
function J.creatorName(memory, profileId)
    local resident = J.jimmyField(memory, "jimmyResident")
    local from = type(resident) == "table" and resident.originalProfile or profileId
    local catalog = ProjectALife and ProjectALife.Catalog
    if from == nil or type(catalog) ~= "table" or type(catalog.npc) ~= "function" then return nil end
    local ok, profile = pcall(catalog.npc, from)
    local general = ok and type(profile) == "table" and type(profile.general) == "table" and profile.general or nil
    if general == nil then return nil end
    local mode = type(general.nameMode) == "string" and string.lower(general.nameMode) or nil
    if mode == "fixed" then return nameText(type(general.fixedName) == "string" and (string.match(general.fixedName, "^%s*(.-)%s*$")) or nil) end
    if mode ~= nil or J.opt("Names_CreatorDisplayName", true) ~= true or not J.isCustomProfile(from) then return nil end
    local name = nameText(type(general.name) == "string" and (string.match(general.name, "^%s*(.-)%s*$")) or nil)
    if name == nil or name == J.names.customDefault or string.find(name, " - ", 1, true) ~= nil then return nil end
    return name
end

-- The old MP relay copy of our fields (memory.admin.jimmy, up to 0.7.2), or nil. The relay no longer writes it (it put
-- the NPC among A-Life's admin spawns: Services/Relay.lua), and the server strips it from old saves; until it has, readers
-- fall back to it where the memory lacks a field.
function J.relayCopy(memory)
    local admin = type(memory) == "table" and memory.admin or nil
    local relay = type(admin) == "table" and admin.jimmy or nil
    return type(relay) == "table" and relay or nil
end

-- One of our memory fields, straight or from the old relay copy (J.relayCopy).
function J.jimmyField(memory, key)
    if type(memory) ~= "table" then return nil end
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay ~= nil and relay[key] or nil
end

-- One of the presets made in A-Life's NPC Creation panel (its CustomProfiles list, on every machine)?
function J.isCustomProfile(id)
    local custom = ProjectALife and ProjectALife.CustomProfiles
    if id == nil or type(custom) ~= "table" or type(custom.profiles) ~= "table" then return false end
    for _, profile in ipairs(custom.profiles) do
        if type(profile) == "table" and profile.id == id then return true end
    end
    return false
end

-- Make one record's (or a record-to-be's) memory carry one name. Returns "creator" (their preset's name, J.creatorName,
-- into ours and A-Life's), "pushed" (ours into A-Life's), "adopted" (A-Life's as ours) or nil (nothing to do). The preset's name wins once, whenever it is new to them (memory.jimmyCreatorName is the one last written): over a
-- name of ours and A-Life's random one (0.7.0 had made A-Life's draw ours). memory.jimmyNamePushed is the name the two last
-- agreed on: when A-Life's has changed since and ours hasn't (an admin rename in its debug tools), A-Life's is the new one
-- and becomes ours, rather than being put back. profileId: the record's (optional: a resident's original is in memory).
function J.syncName(memory, profileId)
    if type(memory) ~= "table" then return nil end
    local creator = J.creatorName(memory, profileId)
    if creator ~= nil and creator ~= memory.jimmyCreatorName then
        memory.name, memory.personName = creator, creator
        memory.personFirst, memory.personLast = J.splitName(creator)
        memory.jimmyCreatorName, memory.jimmyNamePushed = creator, creator
        J.names.metrics.creator = (J.names.metrics.creator or 0) + 1
        return "creator"
    end
    local ours, theirs = nameText(memory.name) or nameText(memory.displayName), nameText(memory.personName)
    if ours ~= nil and ours == theirs then
        memory.jimmyNamePushed = ours
        return nil
    end
    if ours ~= nil and not (theirs ~= nil and ours == memory.jimmyNamePushed) then
        memory.personName = ours
        memory.personFirst, memory.personLast = J.splitName(ours)
        memory.jimmyNamePushed = ours
        J.names.metrics.pushed = J.names.metrics.pushed + 1
        return "pushed"
    end
    if theirs == nil then return nil end
    memory.name = theirs
    memory.jimmyNamePushed = theirs
    J.names.metrics.adopted = J.names.metrics.adopted + 1
    return "adopted"
end

-- Does this record's name need J.syncName? (one of ours: a resident, or someone we've named; and one of ours whose
-- preset's name hasn't been written yet, or has changed)
function J.nameDiverged(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if m == nil then return false end
    local ours = nameText(m.name) or nameText(m.displayName)
    if ours == nil and m.jimmyResident == nil then return false end
    local creator = J.creatorName(m, record.profileId)
    if creator ~= nil and creator ~= m.jimmyCreatorName then return true end
    if ours == nil then return nameText(m.personName) ~= nil end
    return ours ~= m.personName
end

-- ---------------------------------------------------------------- the same person on the road
-- A member of an off-screen squad comes on the map as a new record every time (RenderProtocol.memoryFor builds its memory
-- from the squad: only identitySeed and shellState are the member's), and A-Life draws a person name from the record's uid
-- (Names.assign, unless memory.personName is already set). So someone of ours on a trip (a mission party, an expedition)
-- came on as a stranger with another name, having forgotten who they'd introduced themselves to and what they thought of
-- each player. J.carryIdentity puts a saved memory's identity on the memory A-Life is about to make that record with:
-- the body keeps its own uid and A-Life's squad fields, and only who they are comes from the saved copy. true when it did.
J.identityFields = { "name", "personName", "personFirst", "personLast", "introducedTo", "opinion", "social" }

local function deepCopy(value, depth)
    if type(value) ~= "table" or depth > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deepCopy(v, depth + 1) end
    return out
end

function J.carryIdentity(memory, saved)
    if type(memory) ~= "table" or type(saved) ~= "table" then return false end
    local carried = false
    for _, key in ipairs(J.identityFields) do
        local value = saved[key]
        if value ~= nil and value ~= "" then
            memory[key] = deepCopy(value, 0)
            carried = true
        end
    end
    -- (a saved name of ours with no person name yet: A-Life's would be drawn from the new uid)
    if nameText(memory.personName) == nil and nameText(memory.name) ~= nil then
        memory.personName = memory.name
        memory.personFirst, memory.personLast = J.splitName(memory.name)
    end
    return carried
end

-- The other way, as the stand-in comes off the map: what they learnt on the road goes into the saved copy. Everyone they
-- introduced themselves to stays introduced; of each opinion and talk row (A-Life's NpcOpinion / TalkSocial rows, each
-- stamped with the world hour it last changed, `at`) the newer one is kept. true when the saved copy changed.
function J.learnIdentity(saved, memory)
    if type(saved) ~= "table" or type(memory) ~= "table" then return false end
    local changed = false
    if type(memory.introducedTo) == "table" then
        local met = type(saved.introducedTo) == "table" and saved.introducedTo or {}
        for key, known in pairs(memory.introducedTo) do
            if known == true and met[key] ~= true then met[key], changed = true, true end
        end
        saved.introducedTo = met
    end
    for _, field in ipairs({ "opinion", "social" }) do
        if type(memory[field]) == "table" then
            local rows = type(saved[field]) == "table" and saved[field] or {}
            for key, row in pairs(memory[field]) do
                if type(row) == "table" then
                    local old = rows[key]
                    local newAt, oldAt = tonumber(row.at), type(old) == "table" and tonumber(old.at) or nil
                    if type(old) ~= "table" or (newAt ~= nil and (oldAt == nil or newAt > oldAt)) then
                        rows[key], changed = deepCopy(row, 0), true
                    end
                end
            end
            saved[field] = rows
        end
    end
    return changed
end

-- ---------------------------------------------------------------- our parties on the road
-- Features that send people off the map as an A-Life squad (Residents' missions, Expeditions) say which squads are theirs,
-- so others can leave those people alone (no inviting a stand-in to a base: their real record is the saved one) without
-- calling the feature. def: { onTrip = fn(squadId) -> bool, savedFor = fn(squad, index, memory) -> saved memory or nil,
-- mine = fn(squadId, playerKey) -> bool (one of that player's own parties) }.
J.trips = {}
function J.addTrip(feature, def)
    if type(def) == "table" then J.trips[feature] = def end
end

-- The trip def (above) whose party squadId is, or nil. Only features switched on count.
function J.tripOf(squadId)
    if squadId == nil then return nil end
    for feature, def in pairs(J.trips) do
        if J.enabled(feature) and type(def.onTrip) == "function" then
            local ok, yes = pcall(def.onTrip, squadId)
            if ok and yes == true then return def end
        end
    end
    return nil
end

-- One of our parties' squads (J.tripOf), remembered J.tripCacheMs per squad id: asked for every NPC on every decision
-- (Features/Ownership), where each ask would read the features' saved data. On a server or in single player only: the
-- features' data isn't on an MP client (there the members' relayed jimmyTrip says it, J.oursToRun).
J.tripCacheMs = 2000
J.tripCache = { ids = {}, n = 0 }
function J.onTrip(squadId, nowMs)
    if squadId == nil or not J.isAuthority() then return false end
    nowMs = nowMs or J.nowMs()
    local cache = J.tripCache
    local hit = cache.ids[squadId]
    if hit ~= nil and nowMs >= hit.at and nowMs - hit.at < J.tripCacheMs then return hit.yes end
    if cache.n >= 256 then cache.ids, cache.n = {}, 0 end
    if hit == nil then cache.n = cache.n + 1 end
    local yes = J.tripOf(squadId) ~= nil
    cache.ids[squadId] = { at = nowMs, yes = yes }
    return yes
end

-- ---------------------------------------------------------------- people we run
-- Someone one of our features runs, whom A-Life's routines for everyone else leave to us (A-Life 1.5's Evolution gear,
-- day trips, side jobs and rest windows, companions, the tower war's clearance: Features/Ownership): a resident
-- (memory.jimmyResident), on one of our follow / wait orders while it lasts (a captive's hold too: F.heldByUs), a trader
-- or refugee on one of our visits (memory.jimmyTrader), out on one of our missions (memory.jimmyMission), or a member of
-- a party squad of ours on the map (memory.jimmyTrip, stamped as their trip's feature brings them on: a base's mission,
-- an outpost's expedition; on a server also J.onTrip of their squad, for one brought on before the stamp). Our fields are
-- read straight or from the old relay copy (J.jimmyField), so this holds on the machine running the NPC too (Relay
-- carries them all). Returns why: "resident", "order", "visit", "mission" or "trip"; nil for anyone else.
function J.oursToRun(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    if type(J.jimmyField(memory, "jimmyResident")) == "table" then return "resident" end
    if J.jimmyField(memory, "jimmyMission") ~= nil then return "mission" end
    if J.jimmyField(memory, "jimmyTrader") ~= nil then return "visit" end
    if J.jimmyField(memory, "jimmyTrip") ~= nil then return "trip" end
    local order = J.jimmyField(memory, "jimmyOrder")
    if type(order) == "table" and (hours or J.worldHours()) < (tonumber(order.untilHours) or 0) then return "order" end
    if (memory.squadId ~= nil and J.onTrip(memory.squadId))
            or (memory.groupId ~= nil and memory.groupId ~= memory.squadId and J.onTrip(memory.groupId)) then
        return "trip"
    end
    return nil
end

-- A-Life 1.5's companions (Companions.recruit: memory.companion = { owner = a player's key, state }): A-Life feeds, heals,
-- orders and keeps them itself, so our residency, missions, needs and wound care leave them alone. memory: the record's.
-- (memory.companionKept is one dismissed and waiting to be taken back by the same player: no companion until then.)
function J.alifeCompanion(memory)
    local entry = type(memory) == "table" and memory.companion or nil
    return type(entry) == "table" and type(entry.owner) == "string" and entry.owner ~= ""
end

-- Features/Ownership keeps A-Life 1.5's companion recruit off the people we run, but asks here first: a feature may let one
-- of its own go with a player (J.allowCompanion(id, fn(record, player) -> true): Residents for a resident of a base that
-- player belongs to). Around a recruit it lets through it emits "companionTaking" (before A-Life writes) and
-- "companionTaken" (once A-Life took them), both with ctx = { uid, record (as read before), player, key, saved = {} }.
J.companionAllows = J.companionAllows or {}
function J.allowCompanion(id, fn) J.companionAllows[id] = fn end

-- A-Life 1.5's companions switched on (its Companions.enabled: the Companions_Enabled sandbox option). False on 1.4.6.
function J.alifeCompanionsOn()
    local C = ProjectALife and ProjectALife.Companions
    if type(C) ~= "table" or type(C.recruit) ~= "function" then return false end
    return type(C.enabled) ~= "function" or C.enabled() == true
end

-- Would A-Life take this one on for this player, as its talk row would have it (CompanionTalk.eligible,
-- ALifeCompanionTalk.lua 63-76) less its candidate and reputation checks, which the open recruit skips for ours: its
-- companions on, nobody's companion yet, room under its cap (CompanionRules.maxPerPlayer) for this player, and its
-- "Come with me" row switched on (TalkRowHook.enabled: its talk2_hook and companionfix_talk experiments). true, or false
-- and A-Life's reason word.
function J.alifeCompanionRoom(record, player)
    local C = ProjectALife and ProjectALife.Companions
    if not J.alifeCompanionsOn() then return false, "candidate" end
    local hook = ProjectALife.TalkRowHook
    local row = type(hook) == "table" and type(hook.rows) == "table" and hook.rows.CMP_COME or nil
    if row ~= nil and type(hook.enabled) == "function" and hook.enabled(row) ~= true then return false, "off" end
    if J.alifeCompanion(type(record) == "table" and record.memory or nil) then return false, "owned" end
    local key = type(C.playerKey) == "function" and C.playerKey(player) or J.playerKey(player)
    if key == nil then return false, "full" end
    local rules = type(C.rules) == "function" and C.rules() or nil
    local cap = type(rules) == "table" and tonumber(rules.maxPerPlayer) or nil
    if cap ~= nil and type(C.roster) == "function" and #C.roster(key) >= cap then return false, "full" end
    return true
end
function J.companionAllowed(record, player)
    for _, fn in pairs(J.companionAllows) do
        local ok, yes = pcall(fn, record, player)
        if ok and yes == true then return true end
    end
    return false
end

-- An NPC's zombie infection, { atHours, turnAtHours }, or nil. Ours (memory.jimmyInfection, from ZombieBites; straight or
-- the old relay copy) first; else A-Life's own turn time (memory.infectedTurnAtHours, ShellSimulation.infect), which
-- keeps no start: that is put the world's typical time to turn (Sandbox Mortality, the middle of its range) earlier.
J.infectionSpanHours = 48   -- (no Mortality to read)
function J.infectionOf(memory)
    if type(memory) ~= "table" then return nil end
    local relay = J.relayCopy(memory) or nil
    local ours = memory.jimmyInfection
    if ours == nil and relay ~= nil then ours = relay.jimmyInfection end
    if type(ours) == "table" then return ours end
    local turnAt = tonumber(memory.infectedTurnAtHours)
    if turnAt == nil then return nil end
    local span = J.infectionSpanHours
    local sim = ProjectALife.ShellSimulation
    if type(sim) == "table" and type(sim.mortalityHours) == "function" and type(sim.loreValue) == "function" then
        local ok, hours = pcall(function() return sim.mortalityHours(sim.loreValue("Mortality", 5), 0.5) end)
        if ok and tonumber(hours) ~= nil then span = tonumber(hours) end
    end
    return { atHours = turnAt - span, turnAtHours = turnAt, alife = true }
end

-- An NPC A-Life brought to a player's house (SafehouseVisit): memory.visit while they're at the door, memory.guest
-- once a player let them in. Each stamp lives until its untilHours, and lapses J.visitRenewHours after its last renewal
-- (A-Life renews it while the visit runs, and clears a stale one on the server; MP clients see both, PROTECTED fields).
-- Returns "guest" or "visit" and the stamp, or nil. Never for one of our residents (a stamp
-- left on someone who joined a base from a visit doesn't make them a stranger at it).
J.visitRenewHours = 3
function J.visitorOf(memory, hours)
    if type(memory) ~= "table" or memory.jimmyResident ~= nil then return nil end
    hours = hours or J.worldHours()
    for _, kind in ipairs({ "guest", "visit" }) do
        local stamp = memory[kind]
        if type(stamp) == "table" and hours <= (tonumber(stamp.untilHours) or -math.huge)
                and hours <= (tonumber(stamp.renewedHours) or -math.huge) + J.visitRenewHours then
            return kind, stamp
        end
    end
    return nil
end

-- A-Life's player houses (SafehouseDirector.store().houses: a claimed safehouse, a marked or flagged base, each a
-- box x1..y2) within margin tiles of the box x1..y2, as a list; empty wherever its director isn't loaded
-- (it is server Lua: the server and single player).
function J.alifeHousesNear(x1, y1, x2, y2, margin)
    local out = {}
    local director = ProjectALife and ProjectALife.SafehouseDirector
    if type(director) ~= "table" or type(director.store) ~= "function" then return out end
    local ok, store = pcall(director.store)
    local houses = ok and type(store) == "table" and store.houses or nil
    if type(houses) ~= "table" then return out end
    margin = tonumber(margin) or 0
    for _, house in pairs(houses) do
        local hx1, hy1 = type(house) == "table" and tonumber(house.x1), type(house) == "table" and tonumber(house.y1)
        local hx2, hy2 = type(house) == "table" and tonumber(house.x2), type(house) == "table" and tonumber(house.y2)
        if hx1 and hy1 and hx2 and hy2 and hx1 <= x2 + margin and hx2 >= x1 - margin and hy1 <= y2 + margin and hy2 >= y1 - margin then
            out[#out + 1] = house
        end
    end
    return out
end

-- A-Life's own hold on an NPC from a talk order (TalkOrders: surrender, follow, leave): memory.orderedTo while
-- its untilMs (real time) lasts.
function J.alifeOrderOf(memory, nowMs)
    if type(memory) ~= "table" then return nil end
    local held = memory.orderedTo
    if type(held) ~= "table" or (nowMs or J.nowMs()) >= (tonumber(held.untilMs) or 0) then return nil end
    return held
end

-- Is this talk intent one of A-Life's orders (TalkOrderRows with an order: hands up, drop, surrender, rob, get out,
-- leave, follow, frisk, at ease; and the typed ones its TalkOrders also takes)?
J.alifeTypedOrders = { HANDS_UP = true, STOP_FREEZE = true, DROP_WEAPON = true, DEMAND_ITEMS = true }
function J.isAlifeOrder(intent)
    if intent == nil then return false end
    if J.alifeTypedOrders[intent] then return true end
    local rows = ProjectALife and ProjectALife.TalkOrderRows
    for _, row in ipairs(type(rows) == "table" and type(rows.defs) == "table" and rows.defs or {}) do
        if type(row) == "table" and row.id == intent and row.order ~= nil then return true end
    end
    return false
end

-- A-Life's own soft refusal (ORD_REFUSE_SOFT, as its TalkOrders refuses an order) for someone one of our features holds:
-- one owner per NPC. Answers for J.talkAnswer: text, "refused".
function J.refuseAlifeOrder(ctx)
    local talk, speech = ProjectALife.Talk, ProjectALife.Speech
    local listener = type(ctx) == "table" and ctx.listener or nil
    local text
    if type(talk) == "table" and type(talk.bark) == "function" and type(listener) == "table" and listener.shell ~= nil then
        local context = {}
        if type(speech) == "table" and type(speech.contextFor) == "function" then
            local ok, c = pcall(speech.contextFor, ctx.record, ctx.player)
            if ok and type(c) == "table" then context = c end
        end
        local ok, said = pcall(talk.bark, ctx.record, listener.shell, ctx.player, "ORD_REFUSE_SOFT", context)
        if ok then text = said end
    end
    return text or "...", "refused"
end

-- ---------------------------------------------------------------- features
-- Each feature declares itself once:
--   J.feature{ id = "promotion", option = "Promote_Enabled",
--     upstream = function() return <A-Life now ships this> end,   -- optional
--     install = function() J.wrap(...) end,                        -- optional
--     commands = { name = function(player, args) end },            -- server
--     gate = function() return <may it run here> end,              -- optional: off when false, whatever the option says
--     diag = function(delta, side) return { key = value } end,     -- side: "ai" | "world"
--     status = function(ctx) return { title = "...", lines = {...} } end }
-- Features never call each other; they share Core helpers and J.emit events.
J.features = J.features or {}
J.featureOrder = J.featureOrder or {}

-- A-Life's FeatureGate runs its own copy of one of the features it took from us only when our def has an `upstream`
-- function (any function: it doesn't call it), or there is no def, and checks that the def exists, not that it's switched
-- on. So a gated feature of ours shows A-Life an `upstream` exactly while our option has it off: A-Life's copy runs instead of neither, and switching ours back on takes it back. Our own install
-- check reads only a def's real `upstream` (rawget), never this one.
-- (The other three it took, picked_over, staged_boarding and calm_down, have no def of ours: A-Life's copy runs.)
J.gatedIds = { war_dead = true, discretion = true, blame = true, breach_policy = true, zombie_focus = true }
function J.gateYields() return true end
function J.gateFallback(def)
    local native = ProjectALife and ProjectALife.NativeFeatures
    if type(native) ~= "table" or native[def.id] ~= true then return false end
    return not J.optionOn(def)
end
J.gateMeta = { __index = function(def, key)
    if key == "upstream" and J.gateFallback(def) then return J.gateYields end
    return nil
end }

function J.feature(def)
    assert(type(def) == "table" and type(def.id) == "string", "feature needs an id")
    local existing = J.features[def.id]
    if existing == nil then J.featureOrder[#J.featureOrder + 1] = def.id end
    J.features[def.id] = def
    if J.gatedIds[def.id] and rawget(def, "upstream") == nil and getmetatable(def) == nil then setmetatable(def, J.gateMeta) end
    if def.install ~= nil then
        J.addInstaller(def.id, function()
            local upstream = rawget(def, "upstream")
            if type(upstream) == "function" then
                local ok, provided = pcall(upstream)
                if ok and provided == true then
                    def.upstreamActive = true
                    J.status[def.id] = "off: A-Life now provides this"
                    J.log("feature " .. def.id .. " disabled: A-Life now provides it")
                    return
                end
            end
            return def.install()
        end)
    end
    for name, handler in pairs(def.commands or {}) do J.command(name, handler) end
    return def
end

-- Is feature id switched on (its sandbox option, and its gate if it has one) and not superseded upstream?
-- The gate is asked live (A-Life's state is only known once a world runs), never at install, so the hooks stay in place and
-- the feature comes back the moment its gate opens.
function J.enabled(id)
    local def = J.features[id]
    if def == nil or def.upstreamActive then return false end
    if not J.optionOn(def) then return false end
    return def.gate == nil or def.gate() == true
end

-- The feature's own sandbox option alone.
function J.optionOn(def)
    if def.option == nil then return true end
    local value = J.opt(def.option, def.default == nil and true or def.default)
    if type(value) == "number" then return value > (def.offValue or 0) end
    return value == true
end

function J.eachFeature(fn)
    for _, id in ipairs(J.featureOrder) do
        local def = J.features[id]
        if def ~= nil then fn(def) end
    end
end

-- ---------------------------------------------------------------- events
J.listeners = J.listeners or {}

function J.on(event, fn)
    J.listeners[event] = J.listeners[event] or {}
    table.insert(J.listeners[event], fn)
end

function J.emit(event, ...)
    for _, fn in ipairs(J.listeners[event] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then J.log("listener for " .. tostring(event) .. " failed: " .. tostring(err)) end
    end
end

-- ---------------------------------------------------------------- commands
-- Client -> server commands (module "ProjectALifeJimmy"). Handlers run on the
-- server; in single player features call their logic directly.
J.commands = J.commands or {}

function J.command(name, handler)
    J.commands[name] = handler
end

-- ---------------------------------------------------------------- A-Life decision modules
-- Register a behaviour module with A-Life (ModuleRegistry.register) and let every behaviour
-- profile run it: A-Life only runs a module an NPC's profile lists in its overlays (or one
-- switched "on" in that NPC's moduleOverrides), so a new id alone would never run.
-- Returns true when it's registered (now or before).
-- J.moduleCalls[id] counts A-Life's calls to each one (the admin self-test checks they really run).
J.moduleIds, J.moduleCalls = J.moduleIds or {}, J.moduleCalls or {}

function J.registerModule(def)
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" or type(def) ~= "table" then return false end
    if type(def.evaluate) == "function" and not def.jimmyCounted then
        local evaluate, id = def.evaluate, def.id
        def.evaluate = function(...)
            J.moduleCalls[id] = (J.moduleCalls[id] or 0) + 1
            return evaluate(...)
        end
        def.jimmyCounted = true
    end
    local known = false
    for _, id in ipairs(J.moduleIds) do if id == def.id then known = true end end
    if not known then J.moduleIds[#J.moduleIds + 1] = def.id end
    if type(registry.modules) ~= "table" or registry.modules[def.id] == nil then
        local ok, done = pcall(registry.register, def)
        if not ok or not done then return false end
    end
    local profiles = ProjectALife.BehaviorProfiles
    for _, profile in ipairs(profiles and type(profiles.definitions) == "table" and profiles.definitions or {}) do
        if type(profile.overlays) == "table" then profile.overlays[def.id] = true end
    end
    if profiles and type(profiles.universalOverlays) == "table" then
        local listed = false
        for _, id in ipairs(profiles.universalOverlays) do if id == def.id then listed = true end end
        if not listed then table.insert(profiles.universalOverlays, def.id) end
    end
    return true
end

-- ---------------------------------------------------------------- A-Life's hostility slot
-- Relations.adapters.reputation(actor, player) -> true / false / nil is A-Life's own (unused) way to
-- say whether an NPC is hostile to a player. It's asked after grudges, recorded hostility and admin
-- overrides, before faction standing. One function fits there, so ours is a chain: the first
-- feature to answer true or false wins, else whoever held the slot before us.
J.hostilityVotes = J.hostilityVotes or {}

function J.voteHostility(id, fn) J.hostilityVotes[id] = fn end

function J.installHostilitySlot()
    local relations = ProjectALife and ProjectALife.Relations
    if type(relations) ~= "table" then return false end
    relations.adapters = type(relations.adapters) == "table" and relations.adapters or {}
    if relations.adapters.jimmyChain then return true end
    local previous = relations.adapters.reputation
    local chain = function(actor, player)
        for _, fn in pairs(J.hostilityVotes) do
            local ok, answer = pcall(fn, actor, player)
            if ok and (answer == true or answer == false) then return answer end
        end
        if type(previous) == "function" then return previous(actor, player) end
        return nil
    end
    relations.adapters.reputation, relations.adapters.jimmyChain = chain, true
    return true
end

-- ---------------------------------------------------------------- text (translations)
-- Every player-facing string lives in Translate/EN/IG_UI.json (keys IGUI_ALJ_*) or
-- ContextMenu.json (ContextMenu_ALJ_*), so translators only add JSON files for their language.
-- J.t(key, ...) fills %1, %2... with the arguments (put numbers' units, like a percent sign, in
-- the argument: translations go through Java string formatting, where a bare percent breaks).
-- J.lines(prefix) is every numbered variation prefix_1, prefix_2, ... (voice lines).
-- A missing key shows the key itself, which check_i18n.py catches before release.
J.textFallback = J.textFallback or {}   -- key -> English: the server's own copy (J.loadServerText), and tests
J.textCache = {}                         -- key -> the game's text as written (false: it has none)

-- A JSON string's escapes (our files: \" \\ \/ \n \t, and \uXXXX for plain ASCII).
local function unescapeJson(v)
    v = string.gsub(v, "\\u(%x%x%x%x)", function(hex)
        local code = tonumber(hex, 16)
        return code and code < 128 and string.char(code) or ""
    end)
    return (string.gsub(v, "\\(.)", function(c)
        if c == "n" then return "\n" elseif c == "t" then return "\t" end
        return c
    end))
end
J.unescapeJson = unescapeJson

-- The game only loads our translations where it shows UI (clients, single player). On a dedicated or hosted server
-- getText has none of our keys, so everything the server worded came out as raw keys: residents' faction names
-- ("IGUI_ALJ_Residents_TheirPeople"), notes it sends to the faction window, the status window, NPC lines. There the
-- English JSON is read once from the mod's folder and used as the fallback. Returns how many texts it read.
J.textFiles = { "IG_UI.json", "ContextMenu.json" }
J.textDirs = { "media/lua/shared/Translate/EN/", "42/media/lua/shared/Translate/EN/", "common/media/lua/shared/Translate/EN/" }
function J.loadServerText()
    if J.serverTextLoaded ~= nil then return J.serverTextLoaded end
    J.serverTextLoaded = 0
    if type(getModFileReader) ~= "function" then return 0 end
    local n = 0
    for _, file in ipairs(J.textFiles) do
        for _, dir in ipairs(J.textDirs) do
            local ok, reader = pcall(getModFileReader, J.MODULE, dir .. file, false)
            if ok and reader ~= nil then
                local got = 0
                local okLine, line = J.call(reader, "readLine")
                while okLine and line ~= nil do
                    local k, v = string.match(tostring(line), '^%s*"([^"]+)"%s*:%s*"(.*)"%s*,?%s*$')
                    if k ~= nil and J.textFallback[k] == nil then J.textFallback[k] = unescapeJson(v) got = got + 1 end
                    okLine, line = J.call(reader, "readLine")
                end
                J.call(reader, "close")
                n = n + got
                if got > 0 then break end
            end
        end
    end
    J.serverTextLoaded = n
    print(string.format("%s server text: read %d English texts from the mod folder", J.TAG, n))
    return n
end

function J.t(key, ...)
    -- Each text is looked up once a session and kept: the game formats it on every lookup, and each %1
    -- with no argument threw and logged a Java exception (15000+ a session from hover tags; getTextOrNull
    -- does it too). The one lookup passes "%1".."%9" as the arguments, so the game hands the placeholders back
    -- filled with themselves and never throws: since 42.21 each of those exceptions printed a stack trace
    -- through our Lua, and that put "[ERRORS]" by the mod's name in the pause menu's mod list.
    if J.serverTextLoaded == nil and type(isServer) == "function" and isServer() then J.loadServerText() end
    local text = J.textCache[key]
    if text == nil then
        local lookup = type(getTextOrNull) == "function" and getTextOrNull or getText
        if type(lookup) == "function" then
            local ok, value = pcall(lookup, key, "%1", "%2", "%3", "%4", "%5", "%6", "%7", "%8", "%9")
            if ok and type(value) == "string" and value ~= key then text = value end
        end
        J.textCache[key] = text or false
    end
    if text == false then text = nil end
    text = text or J.textFallback[key] or tostring(key)
    -- The game hands placeholders back in Java's form ("%1$s"), our English fallback as "%1".
    local args, n = { ... }, select("#", ...)
    local function fill(i)
        local v = args[tonumber(i)]
        if v == nil then return "" end
        if type(v) == "string" and string.sub(v, 1, 5) == "IGUI_" then return J.t(v) end   -- a key as an argument: in the reader's language
        return tostring(v)
    end
    if n > 0 then
        text = (string.gsub(text, "%%(%d)%$[sd]", fill))
        text = (string.gsub(text, "%%(%d)", fill))
    else
        text = (string.gsub(text, "(%%%d)%$[sd]", "%1"))
    end
    text = (string.gsub(text, "%%%%", "%%"))
    return text
end

-- Text the server words for a player travels as keys, so each player's game shows it in their own language (a dedicated
-- server has only the English): a key ("IGUI_..."), J.keyed(key, ...) = { k = key, a = { ... } } whose arguments may
-- be keyed too, or a list of such parts shown one after another. Anything else (a name, an old save's English line)
-- is shown as it is; nil stays nil, so `J.shown(x) or fallback` still works.
function J.keyed(key, ...) return { k = key, a = { ... } } end
function J.shown(value, depth)
    if type(value) == "string" then return string.sub(value, 1, 5) == "IGUI_" and J.t(value) or value end
    if type(value) ~= "table" then return value ~= nil and tostring(value) or nil end
    depth = (depth or 0) + 1
    if depth > 4 then return "" end
    if type(value.k) == "string" then
        local args = {}
        for i, v in ipairs(type(value.a) == "table" and value.a or {}) do
            args[i] = (type(v) == "table" and v.stranger ~= true) and J.shown(v, depth) or J.noticeArg(v)
        end
        return J.t(value.k, unpack(args))
    end
    local out = {}
    for _, part in ipairs(value) do out[#out + 1] = J.shown(part, depth) or "" end
    return table.concat(out)
end

function J.lines(prefix)
    local out = {}
    for i = 1, 99 do
        local key = prefix .. "_" .. i
        local text = J.t(key)
        if text == key then break end
        out[#out + 1] = text
    end
    return out
end

-- A short message to a player, in their own language: in MP the key travels and their client
-- translates it (Notices.lua); in single player it's shown here.
function J.notice(player, key, ...)
    if J.isMultiplayer() then
        J.reply(player, "notice", { key = key, args = { ... } })
    else
        J.showNotice(player, key, { ... })
    end
end

-- A-Life 1.5's journal (ProjectALife.Notice.line): a card on screen and a row in the journal's Log, where its own
-- messages go. Ours go there too, in its category for the feature that sent them (J.noticeCats, by the key's
-- IGUI_ALJ_<Feature>_ part, else "system"), keyed by key and text so the same message again merges into one row while
-- different ones keep their own. Notice.line shows no halo of its own, and answers false where it can't take the line
-- (no journal: A-Life 1.4.6, a dedicated server, the HUD not up yet), so the halo note is shown only then. Its journal is
-- player 1's: split-screen's other players keep the halo. While a talk window is open A-Life holds back every card below
-- priority 3 (UI2Notify.quiet) and drops one still waiting after 20 s, so a line taken then could show nowhere (a trade
-- beside the talk window): then the line goes into the Log only (silent, J.noticeHeld) and the halo note shows it.
J.noticeCats = { Standing = "rep", Grudges = "rep", Hostile = "rep", Mercy = "rep",
    Medic = "crew", Treat = "crew", Injury = "crew", Equip = "crew", Friendlies = "crew", Roster = "crew", Residents = "crew",
    Missions = "task", Expeditions = "task",
    Bases = "base", Stores = "base", Doors = "base", Homes = "base", Growth = "base", Jobs = "base", FactionPage = "base",
    News = "base", Traders = "base", Refugees = "base", TraderStay = "base",
    Sieges = "danger", Trade = "talk", Gifts = "talk", Holdup = "talk" }

function J.noticeCat(key)
    local feature = string.match(tostring(key or ""), "^IGUI_ALJ_([^_]+)_")
    return feature ~= nil and J.noticeCats[feature] or "system"
end

-- Would A-Life's journal hold a card of category cat back now (a talk window open, the card below priority 3)?
function J.noticeHeld(cat)
    local notify = type(ProjectALife) == "table" and ProjectALife.UI2Notify or nil
    if type(notify) ~= "table" or type(notify.quiet) ~= "function" then return false end
    local ok, quiet = pcall(notify.quiet)
    if not ok or quiet ~= true then return false end
    local cats = type(notify.cats) == "table" and notify.cats or {}
    local def = type(cats[cat]) == "table" and cats[cat] or cats.system
    return (type(def) == "table" and tonumber(def.prio) or 0) < 3
end

-- text shown to player: into the journal when A-Life 1.5 takes it, else as a halo note (rgb, ms: its colour and time;
-- J.notice's by default). cat: the journal category (J.noticeCat(key) when nil). Returns "journal" (a card and a Log row),
-- "held" (a Log row and the halo: a talk window is open) or "halo".
function J.halo(player, text, key, cat, r, g, b, ms)
    local N = type(ProjectALife) == "table" and ProjectALife.Notice or nil
    local where = "halo"
    if player ~= nil and type(N) == "table" and type(N.line) == "function" then
        local first = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if first == nil or first == player then
            cat = cat or J.noticeCat(key)
            local held = J.noticeHeld(cat)
            local ok, taken = pcall(N.line, cat, text, nil, "jeem:" .. tostring(key or "") .. ":" .. tostring(text),
                held and { silent = true } or nil)
            if ok and taken == true then
                if not held then return "journal" end
                where = "held"
            end
        end
    end
    J.call(player, "setHaloNote", text, r or 200, g or 220, b or 120, ms or 300)
    return where
end

-- A notice's key and arguments shown to player here (J.notice in single player, Notices.lua for the server's).
function J.showNotice(player, key, args)
    local text = J.t(key, unpack(J.noticeArgs(type(args) == "table" and args or {})))
    return J.halo(player, text, key), text
end

-- A notice's arguments as shown (J.noticeArg each).
function J.noticeArgs(args)
    local out = {}
    for i, v in pairs(args) do out[i] = J.noticeArg(v) end
    return out
end

function J.reply(player, command, args)
    if type(sendServerCommand) == "function" then
        sendServerCommand(player, J.MODULE, command, args or {})
    end
end

if Events ~= nil and Events.OnClientCommand and not J.commandRouterAdded then
    J.commandRouterAdded = true
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= J.MODULE then return end
        local handler = J.commands[command]
        if handler == nil then return end
        local ok, err = pcall(handler, player, args)
        if not ok then J.log("command " .. tostring(command) .. " failed: " .. tostring(err)) end
    end)
end

-- ---------------------------------------------------------------- install
function J.addInstaller(feature, fn)
    J.installers[#J.installers + 1] = { feature = feature, fn = fn, done = false }
end

-- An installer returns this when it has nothing to install on this A-Life: no status line, not counted, not retried.
J.NOTHING_TO_INSTALL = {}

J.addInstaller("talk", function() J.installTalkHook() end)   -- the shared conversation hook (above)
J.addInstaller("orders", function() J.installFollowHook() end)   -- follow orders aimed at a spot (above)

-- Run every installer that hasn't fully succeeded yet. Called when a world
-- starts, not at boot: in single player and on MP clients, A-Life's server/
-- Lua (SpawnPolicy, Talk, Reputation, ...) and our own server/ files only load
-- when a game starts. An installer whose hooks were missing is retried on the
-- next pass; one that succeeded is left alone (J.wrap is idempotent anyway).
local function installAll(reason)
    if type(ProjectALife) ~= "table" then
        J.log("Project A-Life not loaded; patch inactive")
        return
    end
    if not J.modeLogged then
        J.modeLogged = true
        J.log("A-Life " .. tostring(J.alifeVersion() or "(version unknown)") .. " found")
    end
    local ran, ok, disabled = 0, 0, 0
    for _, entry in ipairs(J.installers) do
        if not entry.done then
            ran = ran + 1
            J.status[entry.feature], entry.silent = nil, nil
            local success, err = pcall(entry.fn)
            if success and err == J.NOTHING_TO_INSTALL then
                J.status[entry.feature] = nil
                entry.done, entry.silent = true, true
            elseif not success then
                J.status[entry.feature] = "error " .. tostring(err)
                J.log("feature " .. entry.feature .. " failed to install: " .. tostring(err))
            elseif J.status[entry.feature] == nil then
                J.status[entry.feature] = "ok"
                entry.done = true
            elseif string.sub(tostring(J.status[entry.feature]), 1, 4) == "off:" then
                entry.done = true -- superseded upstream: final, don't retry
            end
        end
    end
    for _, entry in ipairs(J.installers) do
        if entry.silent then -- (nothing to install here: in neither count)
        elseif entry.done then ok = ok + 1 else disabled = disabled + 1 end
    end
    J.pendingInstalls = disabled
    -- Periodic retries stay quiet unless something newly installed.
    if ran > 0 and (reason ~= "retry" or ok ~= J.lastInstalledCount) then
        J.log(string.format("v%s installed (%s): %d ok, %d disabled", J.version, reason, ok, disabled))
    end
    J.lastInstalledCount = ok
end

J.installAll = installAll

if Events ~= nil then
    if Events.OnServerStarted then Events.OnServerStarted.Add(function() installAll("server") end) end
    if Events.OnGameStart then Events.OnGameStart.Add(function() installAll("game") end) end
    -- Start events fire once; keep retrying anything still missing a hook (for
    -- tables A-Life creates later) once a game minute until everything is in.
    if Events.EveryOneMinute then
        Events.EveryOneMinute.Add(function()
            if (J.pendingInstalls or 0) > 0 then installAll("retry") end
        end)
    end
end

return J
