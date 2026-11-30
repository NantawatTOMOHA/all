-- Hand gifts: say "take this" (or anything A-Life reads as OFFER_ITEM) to someone
-- who isn't hostile, holding an item, and they take it. A-Life has the phrase and
-- its thank-you lines but no handler. The item leaves your hands; you gain
-- standing with their faction (their crew knows at once, the rest when it's
-- reported); an outpost member passes food and medicine to its supplies and
-- weapons and ammo to its armory. Worth and the daily cap: Services/Gifts.
-- The conversation window has it too ("Here, take this", Supplies tab: HandGifts/Choice).
-- The Give window (client/.../HandGifts/GiftWindow.lua) hands over several things from your inventory at
-- once: giftQuote tells it what the gift would do for your standing, giftGive hands them over.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Gifts"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Features/HandGifts/Choice"
local J = ProjectALifeJimmy
local Gifts, A, GW = J.GiftsService, J.ArmoryService, J.GiftWorth

local H = { reach = 8, maxItems = 50, holdMs = 15000, metrics = { given = 0, refused = 0 } }
J.HandGifts = H

local function enabled() return J.enabled("hand_gifts") end

local function say(player, key, ...) J.notice(player, key, ...) end

-- The item in the player's hands (primary first), if it's a real item.
function H.heldItem(player)
    for _, method in ipairs({ "getPrimaryHandItem", "getSecondaryHandItem" }) do
        local _, item = J.call(player, method)
        local _, fullType = J.call(item, "getFullType")
        if item ~= nil and fullType ~= nil and fullType ~= "Base.BareHands" then return item end
    end
    return nil
end

local function takeFrom(player, item)
    J.call(player, "removeFromHands", item)
    J.call(player, "removeAttachedItem", item)
    local _, container = J.call(item, "getContainer")
    if container == nil then
        local _, inventory = J.call(player, "getInventory")
        container = inventory
    end
    J.call(container, "Remove", item)
    if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
        pcall(sendRemoveItemFromContainer, container, item)
    end
end

H.takeFrom = takeFrom

local function outpostOf(record)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.outpostId ~= nil then return memory.outpostId end
    if type(memory.encounter) == "string" and string.sub(memory.encounter, 1, 8) == "outpost:" then return string.sub(memory.encounter, 9) end
    return nil
end

H.outpostOf = outpostOf

local function crewOf(record)
    local actors = ProjectALife.ActorRegistry
    local memory = type(record.memory) == "table" and record.memory or {}
    local out = { record.uid }
    if actors == nil or type(actors.each) ~= "function" or (memory.groupId == nil and memory.outpostId == nil) then return out end
    pcall(actors.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        if r.uid ~= record.uid and r.lifecycle ~= "dead"
                and ((memory.groupId ~= nil and m.groupId == memory.groupId) or (memory.outpostId ~= nil and m.outpostId == memory.outpostId)) then
            out[#out + 1] = r.uid
        end
    end)
    return out
end

-- Give what the player holds to the NPC. Returns true when given.
-- A weapon handed over goes in their hands: now, if this machine runs them (single player),
-- and from their next spawn on (memory.jimmyWeapon, read by ArmedGuards). Either way they keep
-- what they had: in A-Life's saved weapons beside it (Armory.giveWeapon keep). For someone on
-- screen that another machine runs (MP: the owning client), or spawning, it waits as a gift
-- (Armory.pendGift), which that machine puts in their hands within a game minute (Armory.liveTick;
-- it used to wait until they were off screen), or at the latest goes into their saved weapons once
-- they're off screen (H.settleGifts).
-- Past A-Life's 8 saved weapons the last one comes off (Armory.overflow: a resident's store, an outpost's armory).
-- extra.saved: the weapon as the player had it (Armory.capture: condition, parts, the rounds loaded in it), so that's
-- what they get; it used to be a new one of the type, empty, with the player's loaded rounds and magazine gone.
-- extra.rounds: spare rounds for a gun (ammo handed over with it), into A-Life's reserve for its slot.
-- Returns whether it went straight into their hands, the item when it did, and the gift's number when it waits
-- (Armory.pendGift): what a lend for a trip (Equip.lua) finds it by again.
function H.equip(record, fullType, kind, extra)
    extra = type(extra) == "table" and extra or {}
    local saved = type(extra.saved) == "table" and extra.saved or nil
    local rounds = kind == "gun" and math.max(0, math.floor(tonumber(extra.rounds) or 0)) or 0
    local runs = false
    for _, uid in ipairs(J.aiUids()) do if uid == record.uid then runs = true end end
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = runs and watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    local placed, item, giftN = false, nil, nil
    if shell ~= nil then
        local _, inventory = J.call(shell, "getInventory")
        item = A.addSaved(inventory, saved, fullType)
        if item ~= nil then
            local _, data = J.call(item, "getModData")
            if type(data) == "table" then data.ALJGiftHand = true end   -- (a player's: a store pick never takes it off, Armory.applyLive)
            A.ready(shell, item, kind, rounds)   -- (slot, guns allowed, Gael's mark, selected, its rounds, shown)
            placed = true
        end
    end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local fresh = actors and actors.read(record.uid)
    if fresh then
        local off
        local planned = fresh.lifecycle == "dormant" and A.planned(fresh) or nil
        local done = actors.update(fresh.uid, fresh.revision, function(r)
            r.memory = type(r.memory) == "table" and r.memory or {}
            if placed then
                r.memory.jimmyWeapon, r.memory.jimmyDisarmed = A.ours(fullType, rounds, saved, { src = "hand" }), nil   -- (a gift still waiting stays waiting)
            elseif r.lifecycle ~= "dormant" then
                A.pendGift(r.memory, fullType, kind, { saved = saved, rounds = rounds, src = "hand" })
                giftN = tonumber(r.memory.jimmyGiftSeq)
                H.maybePending = true
            else
                off = A.giveWeapon(r.memory, fullType, rounds, kind, { keep = true, planned = planned, saved = saved, src = "hand" })
            end
        end) ~= nil
        if done then A.overflow(fresh, off) end
    end
    return placed, placed and item or nil, giftN
end

-- The body of an NPC this machine has: A-Life's talk lookup, else the Watchdog's binding (single player: the live NPC;
-- a multiplayer server: its own copy, which A-Life saves as they go off screen). nil when there's none.
function H.shellOf(uid)
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.shellFor) == "function" then
        local ok, shell = pcall(talk.shellFor, uid)
        if ok and shell ~= nil then return shell end
    end
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

local function dataOf(item)
    local _, data = J.call(item, "getModData")
    return type(data) == "table" and data or {}
end

-- Into their bag (A-Life's Scavenging.bagFor, else their inventory), marked as scavenged so A-Life saves it and drops it
-- at death, and as traded in (Trade doesn't sell it back). Returns true when it's in.
function H.toBag(shell, item)
    if shell == nil or item == nil then return false end
    local scavenging = ProjectALife and ProjectALife.Scavenging
    local _, inventory = J.call(shell, "getInventory")
    local bag
    if scavenging and type(scavenging.bagFor) == "function" then
        local ok, found = pcall(scavenging.bagFor, shell, inventory)
        bag = ok and found or nil
    end
    local ok, added = J.call(bag or inventory, "AddItem", item)
    if not ok or added == nil then return false end
    local shellState = ProjectALife and ProjectALife.ShellState
    if shellState and type(shellState.markScavenged) == "function" then pcall(shellState.markScavenged, item) end
    dataOf(item).jimmyTradedIn = true
    return true
end

-- Their death drops, as A-Life keeps them (weapons, scavenged things, the ID card, pocket loot).
function H.rebuildDeathItems(shell)
    local death = ProjectALife and ProjectALife.DeathInventory
    if death == nil or type(death.clear) ~= "function" or type(death.add) ~= "function" then return false end
    local _, inventory = J.call(shell, "getInventory")
    local _, items = J.call(inventory, "getItems")
    local _, size = J.call(items, "size")
    pcall(death.clear, shell)
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, fullType = J.call(item, "getFullType")
        local _, weapon = J.call(item, "IsWeapon")
        local d = dataOf(item)
        if fullType ~= "Base.BareHands" and (weapon == true or d.ProjectALifeScavenged or d.ProjectALifeIdentityCard or d.ProjectALifePocketLoot) then
            pcall(death.add, shell, item)
        end
    end
    return true
end

-- Save their checkpoint now, so a respawn doesn't bring back what changed hands (or lose what came in).
function H.checkpoint(record, shell)
    local state, registry = ProjectALife and ProjectALife.ShellState, ProjectALife and ProjectALife.ActorRegistry
    if state == nil or registry == nil or type(state.capture) ~= "function" or type(registry.checkpointActive) ~= "function" then return false end
    local okC, captured = pcall(state.capture, shell)
    if not okC or type(captured) ~= "table" then return false end
    local fresh = registry.read(record.uid) or record
    local ok, done = pcall(registry.checkpointActive, { { uid = fresh.uid, generation = fresh.generation,
        worldPosition = fresh.worldPosition, shellState = captured } })
    return ok and done == true
end

-- Ammo among the things handed over that fits a gun they carry, or the gun handed over with it (weapon: { fullType, kind }):
-- { [item] = { gun = { type, slot }, rounds = n } }, and the rounds that go with the gun handed over. A-Life reloads only
-- from its reserve for the gun's slot, never from the bag (see Armory "rounds for the guns they carry").
function H.fitting(record, shell, weapon, items)
    local guns = A.gunsOf(record, shell)
    if weapon ~= nil and weapon.kind == "gun" and GW.ammoOf(weapon.fullType) ~= nil then
        table.insert(guns, 1, { type = weapon.fullType, slot = "primary", given = true })
    end
    local fits, withGun = {}, 0
    if #guns == 0 then return fits, withGun end
    for _, item in ipairs(items) do
        if Gifts.kind(item) == "ammo" then
            local gun, n = A.fitFor(guns, item)
            if gun ~= nil then
                fits[item] = { gun = gun, rounds = n }
                if gun.given then withGun = withGun + n end
            end
        end
    end
    return fits, withGun
end

-- Rounds that fit a gun they already carry into its reserve (Armory.addRounds), gun by gun. Returns the items whose rounds
-- couldn't go in (the record moved on), for the bag or the armory instead, and how many rounds went in.
function H.creditFits(record, shell, fits)
    local byGun, order = {}, {}
    for item, f in pairs(fits) do
        if not f.gun.given then
            local row = byGun[f.gun.type]
            if row == nil then row = { gun = f.gun, rounds = 0, items = {} } byGun[f.gun.type] = row order[#order + 1] = f.gun.type end
            row.rounds = row.rounds + f.rounds
            row.items[#row.items + 1] = item
        end
    end
    table.sort(order)
    local left, credited = {}, 0
    for _, t in ipairs(order) do
        local row = byGun[t]
        if A.addRounds(record, row.gun, row.rounds, shell) then credited = credited + row.rounds
        else for _, item in ipairs(row.items) do left[#left + 1] = item end end
    end
    return left, credited
end

-- Gifts waiting for someone to go off screen (Armory.pendGift) go into their saved weapons once they're dormant (not
-- while spawning: A-Life puts back what it saved before then). Returns how many people's gifts went in.
-- H.maybePending: skip the scan while none can be waiting (true at start: gifts left from before a restart). It's set
-- again every game hour (H.minute): a gift can come back without a hand-over (a mission's people recreated).
H.maybePending = true
H.rescanHours = 1
function H.settleGifts()
    if not H.maybePending then return 0 end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return 0 end
    local found, waiting = {}, 0
    pcall(actors.each, function(r)
        if type(r.memory) == "table" and r.memory.jimmyGiftPending ~= nil then found[#found + 1] = r.uid end
    end)
    local n = 0
    for _, uid in ipairs(found) do
        local record = actors.read(uid)   -- (as it is now: the scan's copy may be older)
        local off
        local planned = record and record.lifecycle == "dormant" and A.planned(record) or nil
        if record == nil or record.lifecycle == "dead" then   -- (gone: nothing to settle)
        elseif record.lifecycle == "dormant" and not A.settleable(record.memory, planned) then
            -- (nothing saved, no plan, freed or one of ours carried: they wait until A-Life can plan them; no write
            -- until then, the hourly rescan looks again)
        elseif record.lifecycle == "dormant"
                and actors.update(uid, record.revision, function(r) off = A.settleGift(r.memory, planned) end) ~= nil then
            n = n + 1
            A.overflow(record, off)
        else
            waiting = waiting + 1   -- (on screen or spawning; or busy: next minute)
        end
    end
    H.maybePending = waiting > 0
    return n
end

-- Every game minute: the scan (H.settleGifts), armed again once a game hour.
function H.minute(hours)
    hours = tonumber(hours) or J.worldHours()
    if H.rescanAt == nil then H.rescanAt = hours + H.rescanHours
    elseif hours >= H.rescanAt then H.maybePending, H.rescanAt = true, hours + H.rescanHours end
    return H.settleGifts()
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() then return end   -- (not behind the feature's switch: the item has left the player already)
        local ok, err = pcall(H.minute)
        if not ok then J.log("hand gifts: settling gifts failed: " .. tostring(err)) end
    end)
end

H.crewOf = crewOf

-- One weapon changes hands at a time (they carry one; a second was destroyed): the best one (a gun before a melee
-- weapon), the rest stay with the player. Returns the items to hand over and how many weapons were kept back.
function H.oneWeapon(items)
    local out, weapon, kept = {}, nil, 0
    for _, item in ipairs(items) do
        local kind = Gifts.kind(item)
        if kind == "gun" and (weapon == nil or weapon.kind ~= "gun") then weapon = { item = item, kind = kind }
        elseif kind == "melee" and weapon == nil then weapon = { item = item, kind = kind } end
    end
    for _, item in ipairs(items) do
        local kind = Gifts.kind(item)
        if (kind == "gun" or kind == "melee") and item ~= (weapon and weapon.item) then kept = kept + 1
        else out[#out + 1] = item end
    end
    return out, kept
end

-- Give these items to the NPC: one standing gain for the lot (under the daily cap), their crew hears of it.
-- A weapon goes in their hands (the best one, a gun before a melee weapon) unless they're an outpost's, whose
-- armory takes weapons and ammo and whose supplies take food and medicine. Ammo that fits the gun handed over, or one
-- they carry, goes into A-Life's spare rounds for it (H.fitting); other ammo goes to their outpost's armory, else into
-- their bag (it used to vanish for anyone with no outpost). Anything else but food goes in the bag of someone with no
-- outpost whose body is here, as in a trade (it used to vanish). Returns items given, points earned.
function H.giveItems(player, record, items, stance)
    if stance == "hostile" then H.metrics.refused = H.metrics.refused + 1 return 0, 0 end
    if type(record) ~= "table" or record.factionId == nil or type(items) ~= "table" or #items == 0 then return 0, 0 end
    local key = J.playerKey(player)
    local memory = type(record.memory) == "table" and record.memory or {}
    local siteId = outpostOf(record)
    local groupId = memory.groupId or (siteId and ("outpost:" .. siteId)) or nil
    local resident = type(memory.jimmyResident) == "table"
    local armory = siteId ~= nil and not resident   -- (an outpost's own guards: its armory takes weapons and ammo)
    local keptWeapons = 0
    if not armory then items, keptWeapons = H.oneWeapon(items) end
    local shell = not armory and H.shellOf(record.uid) or nil
    local weapon
    for _, item in ipairs(armory and {} or items) do
        local kind = Gifts.kind(item)
        if (kind == "gun" or kind == "melee") and (weapon == nil or (kind == "gun" and weapon.kind ~= "gun")) then
            local _, fullType = J.call(item, "getFullType")
            weapon = { item = item, fullType = fullType, kind = kind }
        end
    end
    local fits, withGun = {}, 0
    if not armory then fits, withGun = H.fitting(record, shell, weapon, items) end
    -- (ammo that fits nothing, for someone with no outpost and no body here to carry it: it stays with you)
    if not armory and siteId == nil and shell == nil then
        local keep = {}
        for _, item in ipairs(items) do
            if not (Gifts.kind(item) == "ammo" and fits[item] == nil) then keep[#keep + 1] = item end
        end
        items = keep
    end
    if #items == 0 then return 0, 0, keptWeapons end
    local supplies, bagged, rows = 0, 0, {}
    local loose = {}   -- (ammo for the bag or the armory)
    for _, item in ipairs(items) do
        local kind, sup, standing, rounds = Gifts.worth(item)
        local _, fullType = J.call(item, "getFullType")
        local _, name = J.call(item, "getDisplayName")
        if weapon ~= nil and item == weapon.item then weapon.saved = A.capture(item) end   -- (as you had it: before it leaves you)
        takeFrom(player, item)
        rows[#rows + 1] = { item = item, kind = kind, standing = standing, fullType = fullType, name = tostring(name or fullType),
            caffeine = GW.caffeine(item) }
        if weapon ~= nil and item == weapon.item then
        elseif kind == "ammo" and not armory then
            if fits[item] == nil then loose[#loose + 1] = item end
        elseif siteId ~= nil then
            supplies = supplies + sup
            if kind == "gun" then A.addGun(siteId, fullType) elseif kind == "melee" then A.addMelee(siteId, fullType)
            elseif kind == "ammo" then A.addAmmo(siteId, rounds) end
        elseif kind ~= "food" and shell ~= nil then
            loose[#loose + 1] = item   -- (carried, as a trade's: the Trade window shows it arrived)
        end
    end
    if weapon ~= nil then pcall(H.equip, record, weapon.fullType, weapon.kind, { saved = weapon.saved, rounds = withGun }) end   -- theirs to carry (a resident's, as if from the weapon store)
    local left, credited = H.creditFits(record, shell, fits)
    for _, item in ipairs(left) do loose[#loose + 1] = item end
    local back = {}
    for _, item in ipairs(loose) do
        local _, fullType = J.call(item, "getFullType")
        if siteId ~= nil then A.addAmmo(siteId, GW.rounds(fullType))
        elseif H.toBag(shell, item) then bagged = bagged + 1
        elseif H.giveBack(player, item) then back[item] = true end
    end
    -- Standing only for what they kept: what went back to you earns nothing (or giving it again and again would).
    local total, names, given, food = 0, {}, {}, false
    for _, row in ipairs(rows) do
        if not back[row.item] then
            given[#given + 1] = row.item
            total = total + row.standing
            names[#names + 1] = row.name
            food = food or row.kind == "food"
            J.emit("npcGiven", { uid = record.uid, kind = row.kind, fullType = row.fullType, key = key, caffeine = row.caffeine })
        end
    end
    items = given
    if shell ~= nil and (bagged > 0 or credited > 0) then
        pcall(H.rebuildDeathItems, shell)
        pcall(H.checkpoint, record, shell)
    end
    if #items == 0 then return 0, 0, keptWeapons end
    if siteId ~= nil and supplies > 0 then J.emit("outpostSupplies", { siteId = siteId, amount = supplies }) end
    if siteId ~= nil then pcall(A.assign, siteId) end
    local give = Gifts.allow(key, record.factionId, total)
    local p = type(record.worldPosition) == "table" and record.worldPosition or {}
    if give > 0 then
        J.emit("standingDeed", { key = key, factionId = record.factionId, points = give, kind = "gift",
            x = p.x, y = p.y, witnesses = crewOf(record), groupId = groupId, groupPoints = give * 2,
            act = food and "gift_food" or "gift", uid = record.uid })
    end
    H.metrics.given = H.metrics.given + #items
    if total <= 0 then   -- worth nothing (rotten, rubbish): not "you've given plenty today"
        say(player, #items == 1 and "IGUI_ALJ_Gifts_GaveWorthless" or "IGUI_ALJ_Gifts_GaveManyWorthless", #items == 1 and names[1] or tostring(#items))
    elseif #items == 1 then
        say(player, give > 0 and "IGUI_ALJ_Gifts_Gave" or "IGUI_ALJ_Gifts_GavePlenty", names[1])
    else
        say(player, give > 0 and "IGUI_ALJ_Gifts_GaveMany" or "IGUI_ALJ_Gifts_GaveManyPlenty", tostring(#items), string.format("%.0f", give))
    end
    J.log(string.format("hand gifts: %s gave %d item(s) (%s) to %s (%s): %+.1f standing of %.1f; %d rounds for their guns", tostring(key), #items,
        table.concat(names, ", "), tostring(record.uid), tostring(record.factionId), give, total, withGun + credited))
    return #items, give, keptWeapons
end

-- Back into the player's inventory (something that had nowhere to go).
function H.giveBack(player, item)
    local _, inventory = J.call(player, "getInventory")
    local ok, added = J.call(inventory, "AddItem", item)
    if not ok or added == nil then return false end
    if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
        pcall(sendAddItemToContainer, inventory, item)
    end
    return true
end

-- What's in the player's hands, through the conversation ("Here, take this"). Returns true when given.
function H.give(player, record, stance)
    local item = H.heldItem(player)
    if item == nil then return false end
    return H.giveItems(player, record, { item }, stance) > 0
end

-- ---------------------------------------------------------------- the Give window
local function stanceOf(record, player)
    local talk = ProjectALife and ProjectALife.Talk
    return talk and type(talk.stance) == "function" and talk.stance(record, player) or nil
end

-- May this player give to them now? true, or false and why (hostile / busy / far / unknown).
function H.check(player, record)
    if type(record) ~= "table" or record.lifecycle ~= "active" or record.factionId == nil then return false, "unknown" end
    if stanceOf(record, player) == "hostile" then return false, "hostile" end
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.inCombat) == "function" and talk.inCombat(record) then return false, "busy" end
    local okX, px = J.call(player, "getX")
    local okY, py = J.call(player, "getY")
    local x, y = J.xy(record.worldPosition)
    if okX and okY and x ~= nil and (x - px) ^ 2 + (y - py) ^ 2 > H.reach ^ 2 then return false, "far" end
    -- a trader of ours still talking through a shut door (TraderStock.doorShut)
    local stock = J.TraderStock
    if stock ~= nil and type(stock.doorShut) == "function" then
        local okShut, shut, why = pcall(stock.doorShut, player, record.uid)
        if okShut and shut == true then return false, why or "door_closed" end
    end
    return true
end

-- A-Life 1.4: what this one person thinks of you (NpcOpinion: the gifts, care and harm they remember, read through its
-- priceFactor: 15 percent dearer when they resent you, 10 percent cheaper when they like you) moves the markup our standing
-- label sets, as 1.4's own door trades are priced. Never under H.opinionFloor (their things never go below what they're
-- worth to them, and a trader's buy-and-sell-back loop stays a loss: TraderGoods' rule). nil (no trade) stays nil.
H.opinionFloor = 1.0
function H.opinionMarkup(markup, record, player)
    if markup == nil then return markup end
    local opinion = ProjectALife and ProjectALife.NpcOpinion
    if type(opinion) ~= "table" or type(opinion.priceFactor) ~= "function" or type(record) ~= "table" then return markup end
    local ok, factor = pcall(opinion.priceFactor, record, player)
    factor = ok and tonumber(factor) or nil
    if factor == nil or factor <= 0 or factor == 1 then return markup end
    return math.max(H.opinionFloor, markup * factor)
end

-- What a gift would do: their faction, your standing with it (and what it takes to move it), today's cap.
function H.quote(player, uid)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(uid)
    local ok, why = H.check(player, record)
    -- (a stranger's name goes as J.STRANGER: the player's game words it, GiftWindow.receive)
    local q = { uid = uid, ok = ok, why = why, name = record and J.nameArg(record, player, J.t("IGUI_ALJ_Common_Someone")) or nil }
    if record == nil or record.factionId == nil then return q end
    local S, key = J.StandingService, J.playerKey(player)
    local catalog = ProjectALife and ProjectALife.Catalog
    local okF, faction = false, nil
    if catalog and type(catalog.faction) == "function" then okF, faction = pcall(catalog.faction, record.factionId) end
    q.factionId = record.factionId
    q.faction = okF and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or record.factionId
    q.left, q.cap = Gifts.left(key, record.factionId), Gifts.dailyCap
    if S ~= nil then
        q.own = S.isOwn(key, record.factionId) or nil
        q.label = S.labelFor(key, record.factionId)
        q.points = (S.points(key, record.factionId) or 0) + S.poolBonus(key, record.factionId)
        q.base = S.index[S.defaultLabel(record.factionId, key)]
        q.ladder, q.thresholds = S.ladder, S.thresholds
    end
    local visit = J.TraderStock and J.TraderStock.shopOf(uid) or nil   -- a visiting or resident trader: their goods are a list
    q.isTrader = visit ~= nil or nil
    if ok and visit and J.TraderTrade then pcall(J.TraderTrade.addToQuote, q, player, record, visit)
    elseif ok and J.Trade and type(J.Trade.addToQuote) == "function" then pcall(J.Trade.addToQuote, q, player, record) end
    if ok and q.ok then pcall(H.holdFor, player, record) end   -- (not a trader who's running off)
    return q
end

-- Stand still and face the player while the Trade window is open (it asks again every few seconds): A-Life's own
-- talk hold, as when you speak to them.
function H.holdFor(player, record)
    local talk = ProjectALife and ProjectALife.Talk
    if talk == nil or type(talk.hold) ~= "function" or type(talk.shellFor) ~= "function" then return false end
    local okShell, shell = pcall(talk.shellFor, record.uid)
    if not okShell or shell == nil then return false end
    return pcall(talk.hold, record, shell, player, J.nowMs(), H.holdMs)
end

H.stanceOf = stanceOf

-- Trading inside A-Life's conversation keeps it going: its talk session ends after a minute (ten for a visitor or guest)
-- with no new choice (Talk.session reads state.sessionActivityAtMs), and the Trade window's asks and
-- trades are no choices. Each one counts as activity while that player's talk with them is open (state.menuOpen): a trade
-- or gift, and an ask marked as the player's (args.ask: the grid opened, or baskets changed since the last ask). The
-- grid's timed asks with nothing done don't, so an open grid with nobody at it still lets the talk idle out.
function H.keepTalking(player, uid)
    local talk, speech = ProjectALife and ProjectALife.Talk, ProjectALife and ProjectALife.Speech
    if uid == nil or type(talk) ~= "table" or type(talk.state) ~= "function" or type(talk.states) ~= "table" then return false end
    local okKey, key = false, nil
    if type(speech) == "table" and type(speech.playerKey) == "function" then okKey, key = pcall(speech.playerKey, player) end
    if not okKey or key == nil then key = J.playerKey(player) end
    local open = talk.states[tostring(key) .. ":" .. tostring(uid)]   -- (only a talk that's there: Talk.state would start one)
    if type(open) ~= "table" or open.menuOpen ~= true then return false end
    local now = J.nowMs()
    local ok, state = pcall(talk.state, key, uid, now)
    if not ok or type(state) ~= "table" or state.menuOpen ~= true then return false end
    state.sessionActivityAtMs = now
    return true
end

local function send(player, command, data)
    if J.isMultiplayer() then J.reply(player, command, data)
    elseif J.GiftWindow and type(J.GiftWindow.receive) == "function" then J.GiftWindow.receive(command, data) end
end

-- Items the player may give, by id: in their inventory (bags too), not clothes they're wearing or favourites, at most maxItems.
function H.itemsById(player, ids)
    local _, inventory = J.call(player, "getInventory")
    local out, seen = {}, {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        id = tonumber(id)
        if id ~= nil and not seen[id] and #out < H.maxItems then
            seen[id] = true
            local okFind, item = J.call(inventory, "getItemWithIDRecursiv", id)
            if not okFind or item == nil then okFind, item = J.call(inventory, "getItemWithID", id) end
            local _, worn = J.call(player, "isEquippedClothing", item)
            local _, favourite = J.call(item, "isFavorite")   -- (the window never offers one: a stale list or a forged id may not give it away)
            if item ~= nil and worn ~= true and favourite ~= true then out[#out + 1] = item end
        end
    end
    return out
end

H.send = send

J.command("giftQuote", function(player, args)
    if not enabled() or type(args) ~= "table" then return end
    if args.ask == true then pcall(H.keepTalking, player, args.uid) end
    send(player, "giftQuote", H.quote(player, args.uid))
end)

J.command("giftGive", function(player, args)
    if not enabled() or type(args) ~= "table" then return end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(args.uid)
    local ok, why = H.check(player, record)
    pcall(H.keepTalking, player, args.uid)
    local given, points, kept = 0, 0, 0
    if ok then given, points, kept = H.giveItems(player, record, H.itemsById(player, args.ids), stanceOf(record, player)) end
    send(player, "giftDone", { uid = args.uid, given = given, points = points, keptWeapons = kept, why = not ok and why or nil, quote = H.quote(player, args.uid) })
end)

J.feature{
    id = "hand_gifts", option = "HandGifts_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { hand_gifts = delta("hand_gifts", H.metrics.given) }
    end,
    install = function()
        -- Conversation (J's shared talk hook): empty hands get an answer; a gift is handed over
        -- before A-Life replies (so its reply can thank them).
        J.talkAnswer("hand_gifts_empty", 30, function(ctx)
            if enabled() and J.isAuthority() and ctx.choiceIntent == "OFFER_ITEM" and H.heldItem(ctx.player) == nil then
                return J.t("IGUI_ALJ_Gifts_HoldFirst"), "no_item"
            end
            return nil
        end)
        -- "Want to trade?" / "Let's trade." (HandGifts/Choice): the Trade window opens. A visiting trader answers;
        -- anyone else gives A-Life's own line. Too far for a trade (H.reach) still opens it: A-Life's talk decides who
        -- heard you (12 tiles typed, 25 shouted), and the window says to get closer until you are, so "I'll trade you"
        -- always comes with the window. Only "far": H.check answers unknown, hostile and busy before it.
        J.talkAnswer("hand_gifts_trade", 25, function(ctx)
            if not enabled() or not J.isAuthority() or ctx.record == nil or ctx.intent ~= "ASK_TRADE" then return nil end
            local ok, why = H.check(ctx.player, ctx.record)
            if not ok and why ~= "far" then return nil end
            send(ctx.player, "tradeOpen", { uid = ctx.record.uid, name = J.nameArg(ctx.record, ctx.player, J.t("IGUI_ALJ_Common_Someone")) })
            if J.TraderStock and J.TraderStock.shopOf(ctx.record.uid) then
                local lines = J.lines("IGUI_ALJ_Traders_Welcome")
                if #lines > 0 then return lines[math.floor(J.hash01(tostring(ctx.record.uid) .. ":" .. tostring(ctx.now)) * #lines) + 1], "trade" end
            end
            return nil
        end)
        -- "Let's trade." at an A-Life 1.4 door (Traders, VisitsDoor.lua): our Trade window, through the door or inside.
        if not H.doorTradeHeard then H.doorTradeHeard = true J.on("traderDoorTrade", function(e)
            if not enabled() or not J.isAuthority() or type(e) ~= "table" or e.player == nil or e.uid == nil then return end
            local actors = ProjectALife and ProjectALife.ActorRegistry
            local record = actors and type(actors.read) == "function" and actors.read(e.uid) or nil
            send(e.player, "tradeOpen", { uid = e.uid, name = record and J.nameArg(record, e.player, J.t("IGUI_ALJ_Common_Someone")) or nil })
        end) end
        J.on("talking", function(ctx)
            if not enabled() or not J.isAuthority() or ctx.record == nil or ctx.intent ~= "OFFER_ITEM" then return end
            local talk = ProjectALife.Talk
            if type(talk.inCombat) == "function" and talk.inCombat(ctx.record) then return end
            local stance = type(talk.stance) == "function" and talk.stance(ctx.record, ctx.player) or nil
            H.give(ctx.player, ctx.record, stance)
        end)
    end,
}

return H
