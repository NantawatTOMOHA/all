-- Equip escorts (server, or single player): lend your own people and the people following you kit for a trip, from the
-- Trade window's Equip mode (client/.../HandGifts/GiftWindow.lua; right-click > Equip <name>..., or "Gear up for this."
-- in conversation). No prices and no standing: what you hand over stays yours, and you take it back whenever you like.
-- Who, and whether they're on an escort with you: shared/.../HandGifts/EquipKit.lua.
--   Lent    memory.jimmyEquip = { by = the lender's key, escort, endedAt, items = { { id, k, t, kind, name, n, loc,
--           saved } } }; memory.jimmyEquipSeq numbers the lends (ids stay unique for good: a client's answer to a recall
--           names one). k:
--             weapon   handed over the way a hand gift is (HandGifts.equip: in their hands, as you had it, marked a
--                      player's, src "hand": a pick from the base's weapon stores never swaps it out, Residents/Manage.lua
--                      M.lentWeapon); n: its gift number when it waits for the machine running them, saved: its state.
--             clothes  a resident's: worn in its slot by our Clothes feature (the event "equipClothes", Residents/Dress.lua).
--             carried  in their bag (HandGifts.toBag: saved by A-Life, dropped at death), stamped ALJEquipId.
--             worn     a bag (backpack, satchel, fanny pack) with no lent one in its slot, loc: worn there through A-Life's
--                      dressing plan (EquipWear.lua), tint: its colour. The one you handed over is used up; what was in
--                      it is lent with it as carried things, what they can't take stays with you.
--           Ammo that fits a gun of theirs goes into its spare rounds (HandGifts.fitting) and isn't lent: they shoot it.
--   Back    the window's Take back basket, or Return kit (everything): off their body (the real item, worn as it is now),
--           else out of what A-Life saved for them off screen, else made again as it was lent; what they no longer have
--           (eaten, used up, lost) is gone. A weapon on a body another machine runs (multiplayer) comes off the server's
--           copy now and off theirs through a recall (EquipKit); it is handed over once that machine says it found it,
--           worn and loaded as it was there (E.settleRecalls), and not at all when it didn't. Into the lender's inventory, or for "base" (a resident whose
--           lender isn't near when the escort ends) into their base's stores: weapons as a store weapon going back
--           (Armory.overflow), clothes to the Clothing store, the rest with the loot coming home ("equipToBase").
--   Auto    with Equip_AutoReturn on, once someone lent kit on an escort with you (following or waiting on your order) has
--           been off it for E.graceHours: back to you when you're within E.nearTiles of them, else a resident's goes to
--           their base, anyone else's waits until you're near. Dead: it's on their body (A-Life drops it there).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Gifts"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Features/HandGifts/HandGifts"
require "ProjectALifeJimmy/Features/HandGifts/EquipKit"
require "ProjectALifeJimmy/Features/HandGifts/EquipWear"
require "ProjectALifeJimmy/Services/ClothingSlots"
local J = ProjectALifeJimmy
local Gifts, GW, A, H, EK, EW, S = J.GiftsService, J.GiftWorth, J.ArmoryService, J.HandGifts, J.EquipKit, J.EquipWear, J.ClothingSlots

local E = { maxLent = 20, maxRows = 60, nearTiles = 30, graceHours = 0.25, rescanHours = 1, recallKeep = 8,
    metrics = { lent = 0, back = 0, gone = 0, auto = 0, toBase = 0, recalls = 0 } }
J.Equip = E

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function enabled() return J.enabled("equip") end
local function server() return type(isServer) == "function" and isServer() == true end

function E.autoReturn() return J.opt("Equip_AutoReturn", true) == true end

local function dataOf(item)
    local _, data = J.call(item, "getModData")
    return type(data) == "table" and data or {}
end

local function sendAdd(inventory, item)
    if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, inventory, item) end
end

-- What's in a bag (one level), as a list.
local function contentsOf(bag)
    local _, inner = J.call(bag, "getInventory")
    local okItems, items = J.call(inner, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local out = {}
    for i = 0, (tonumber(size) or 0) - 1 do out[#out + 1] = items:get(i) end
    return out
end

-- Bags to wear first (so they fit), then the rest you picked, then what's in the bags. Returns the list and item ->
-- location key.
function E.wearFirst(record, items)
    local wearAt, used, bags, inside, rest, seen = {}, {}, {}, {}, {}, {}
    for _, item in ipairs(items) do
        local loc = EW.slotOf(item)
        if loc ~= nil and not used[loc] and not EW.taken(record, loc) then
            wearAt[item], used[loc] = loc, true
            bags[#bags + 1], seen[item] = item, true
        end
    end
    for _, bag in ipairs(bags) do
        for _, x in ipairs(contentsOf(bag)) do
            if not seen[x] then inside[#inside + 1], seen[x] = x, true end
        end
    end
    for _, item in ipairs(items) do
        if not seen[item] then rest[#rest + 1], seen[item] = item, true end
    end
    local out = {}
    for _, list in ipairs({ bags, rest, inside }) do for _, x in ipairs(list) do out[#out + 1] = x end end
    return out, wearAt
end

-- The lent kit (memory.jimmyEquip), or nil.
function E.kitOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local kit = memory and memory.jimmyEquip or nil
    if type(kit) ~= "table" or type(kit.items) ~= "table" then return nil end
    return kit
end

-- May this player equip them now? H.check (here, not hostile, not fighting, near enough, no shut door), and theirs to
-- equip (EK.eligible), and no one else's kit on them. true, or false and why.
function E.check(player, record)
    local ok, why = H.check(player, record)
    if not ok then return false, why end
    local mine = EK.eligible(record, player)
    if not mine then return false, "not_yours" end
    local kit = E.kitOf(record)
    if kit ~= nil and #kit.items > 0 and kit.by ~= nil and not J.sameSide(kit.by, J.playerKey(player)) then return false, "lent_by_other" end
    return true
end

-- ---------------------------------------------------------------- what the window shows of them
-- Their kit for the window: what you lent (id: takeable) first, then what's theirs (no id): weapons they carry, the spare
-- rounds for their gun, clothes from the base's store, what they carry. { { id, fullType, name, kind, part, lent, n } }.
function E.kitRows(record, shell)
    local rows, lentCount = {}, {}
    local kit = E.kitOf(record)
    for _, e in ipairs(kit and kit.items or {}) do
        rows[#rows + 1] = { id = e.id, fullType = e.t, name = e.name or e.t, kind = e.kind or "other", part = e.k, lent = true }
        local k = tostring(e.k) .. "|" .. tostring(e.t)
        lentCount[k] = (lentCount[k] or 0) + 1
    end
    local function own(part, t, name, kind, n)
        if t == nil then return end
        local k = part .. "|" .. tostring(t)
        if (lentCount[k] or 0) > 0 then lentCount[k] = lentCount[k] - 1 return end   -- (that one is what you lent)
        if #rows < E.maxRows then rows[#rows + 1] = { fullType = t, name = name or t, kind = kind or "other", part = part, n = n } end
    end
    local memory = type(record.memory) == "table" and record.memory or {}
    local carried = {}
    if shell ~= nil then
        local _, inventory = J.call(shell, "getInventory")
        local okItems, items = J.call(inventory, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local item = items:get(i)
            local kind = Gifts.kind(item)
            local _, t = J.call(item, "getFullType")
            if (kind == "gun" or kind == "melee") and t ~= "Base.BareHands" then
                local _, name = J.call(item, "getDisplayName")
                own("weapon", t, name and tostring(name) or nil, kind)
            end
        end
        local scavenging = ProjectALife and ProjectALife.Scavenging
        if scavenging and type(scavenging.carried) == "function" then
            local ok, list = pcall(scavenging.carried, shell, inventory)
            if ok and type(list) == "table" then carried = list end
        end
        local rounds = tonumber(dataOf(shell).ProjectALifePrimaryAmmoUnits)
        if rounds ~= nil and rounds > 0 then own("rounds", "rounds", nil, "ammo", math.floor(rounds)) end
    else
        local ours = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon.fullType or nil
        if A.real(ours) then own("weapon", ours, nil, "gun") end
        for _, w in ipairs(A.ownWeapons(record)) do own("weapon", w.type, nil, "gun") end
    end
    local resident = type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local keys = {}
    for loc in pairs(resident and type(resident.clothes) == "table" and resident.clothes or {}) do keys[#keys + 1] = tostring(loc) end
    table.sort(keys)
    for _, loc in ipairs(keys) do
        local v = resident.clothes[loc]
        if type(v) == "table" and type(v.t) == "string" then own("clothes", v.t, nil, "other") end
    end
    for _, item in ipairs(carried) do
        local kind = Gifts.kind(item)
        local d = dataOf(item)
        if kind ~= "gun" and kind ~= "melee" and not J.isa(item, "InventoryContainer") and not d.ProjectALifeIdentityCard then
            local _, t = J.call(item, "getFullType")
            local _, name = J.call(item, "getDisplayName")
            own("carried", t, name and tostring(name) or nil, kind)
        end
    end
    return rows
end

-- The window's quote: { uid, mode = "equip", ok, why, name, resident, escort, auto, kit }.
function E.quote(player, uid)
    local reg = actors()
    local record = reg and reg.read(uid)
    local ok, why = E.check(player, record)
    local q = { uid = uid, mode = "equip", ok = ok, why = why, name = record and J.nameArg(record, player, J.t("IGUI_ALJ_Common_Someone")) or nil }
    if record == nil then return q end
    q.resident = EK.resident(record) or nil
    q.escort = EK.escorting(record, player) or nil
    q.auto = E.autoReturn() or nil
    q.kit = E.kitRows(record, H.shellOf(record.uid))
    if ok then pcall(H.holdFor, player, record) end
    return q
end

-- ---------------------------------------------------------------- lending
-- Write the new lends into memory.jimmyEquip (made if missing, by = key), numbering them. Returns true when written.
local function addLent(uid, key, escort, entries)
    local reg = actors()
    for _ = 1, 2 do   -- (a write that lost a race is tried again on a fresh read)
        local fresh = reg and reg.read(uid)
        if fresh == nil then return false end
        local done = reg.update(uid, fresh.revision, function(r)
            r.memory = type(r.memory) == "table" and r.memory or {}
            local kit = type(r.memory.jimmyEquip) == "table" and type(r.memory.jimmyEquip.items) == "table" and r.memory.jimmyEquip
                or { by = key, items = {} }
            kit.by = kit.by or key
            kit.escort = kit.escort or escort or nil
            for _, e in ipairs(entries) do kit.items[#kit.items + 1] = e end
            r.memory.jimmyEquip = kit
        end) ~= nil
        if done then E.maybeLent = true return true end
    end
    return false
end

-- The next lend id on this record (memory.jimmyEquipSeq), written at once so it's never handed out twice.
local function nextIds(uid, n)
    local reg = actors()
    local first
    for _ = 1, 2 do
        local fresh = reg and reg.read(uid)
        if fresh == nil then return nil end
        local done = reg.update(uid, fresh.revision, function(r)
            r.memory = type(r.memory) == "table" and r.memory or {}
            first = (tonumber(r.memory.jimmyEquipSeq) or 0) + 1
            r.memory.jimmyEquipSeq = first + n - 1
        end) ~= nil
        if done then return first end
    end
    return nil
end

-- Lend these items: see the header. Returns { lent, kept (weapons left with you: one at a time), refused (no room, or
-- nowhere to put them), why }.
function E.give(player, record, items)
    local out = { lent = 0, kept = 0, refused = 0 }
    if type(items) ~= "table" or #items == 0 then return out end
    local key = J.playerKey(player)
    local kit = E.kitOf(record)
    local room = E.maxLent - (kit and #kit.items or 0)
    local wearAt
    items, wearAt = E.wearFirst(record, items)
    items, out.kept = H.oneWeapon(items)
    if #items > room then
        out.refused = #items - math.max(0, room)
        local keep = {}
        for i = 1, math.max(0, room) do keep[i] = items[i] end
        items = keep
        out.why = "full"
    end
    if #items == 0 then return out end
    local resident = EK.resident(record)
    local escort = EK.escorting(record, player)
    local shell = H.shellOf(record.uid)
    local weapon
    for _, item in ipairs(items) do
        local kind = Gifts.kind(item)
        if (kind == "gun" or kind == "melee") and (weapon == nil or (kind == "gun" and weapon.kind ~= "gun")) then
            local _, fullType = J.call(item, "getFullType")
            weapon = { item = item, fullType = fullType, kind = kind }
        end
    end
    local fits, withGun = H.fitting(record, shell, weapon, items)
    local first = nextIds(record.uid, #items)
    if first == nil then out.why = "moving" out.refused = out.refused + #items return out end
    local entries, nextId, bagged = {}, first, false
    local function entry(item, k, extra)
        local _, t = J.call(item, "getFullType")
        local _, name = J.call(item, "getDisplayName")
        local e = { id = nextId, k = k, t = t, kind = Gifts.kind(item), name = tostring(name or t) }
        for f, v in pairs(extra or {}) do e[f] = v end
        nextId = nextId + 1
        entries[#entries + 1] = e
        return e
    end
    local loose = {}
    for _, item in ipairs(items) do
        local _, t = J.call(item, "getFullType")
        if weapon ~= nil and item == weapon.item then
            local saved = A.capture(item)   -- (as you had it: before it leaves you)
            H.takeFrom(player, item)
            local okEquip, placedOrErr, real, n = pcall(H.equip, record, t, weapon.kind, { saved = saved, rounds = withGun })
            if okEquip then
                local e = entry(item, "weapon", { saved = saved, n = tonumber(n) })
                if real ~= nil then dataOf(real).ALJEquipId = e.id end
            else
                J.log("equip: handing a weapon over failed: " .. tostring(placedOrErr))
                if not H.giveBack(player, item) then loose[#loose + 1] = item end
                out.refused = out.refused + 1
            end
        elseif wearAt[item] ~= nil then
            -- (put on below, once what's in it has gone)
        elseif fits[item] ~= nil then
            H.takeFrom(player, item)   -- (rounds for a gun of theirs: credited below)
        else
            local ctx
            if resident and J.ClothingSlots and J.ClothingSlots.ofItem(item) ~= nil then
                local _, inventory = J.call(player, "getInventory")
                ctx = { op = "give", record = record, item = item, key = key, into = inventory }
                J.emit("equipClothes", ctx)
            end
            if ctx ~= nil and ctx.done == true then
                H.takeFrom(player, item)
                entry(item, "clothes", { loc = ctx.loc })
            elseif shell ~= nil then
                H.takeFrom(player, item)
                if H.toBag(shell, item) then
                    entry(item, "carried")
                    dataOf(item).ALJEquipId = entries[#entries].id
                    bagged = true
                elseif not H.giveBack(player, item) then
                    loose[#loose + 1] = item
                else
                    out.refused = out.refused + 1
                end
            else
                out.refused = out.refused + 1   -- (no body here to carry it: it stays with you)
                out.why = out.why or "unloaded"
            end
        end
    end
    for _, item in ipairs(items) do
        local loc = wearAt[item]
        if loc ~= nil then
            for _, x in ipairs(contentsOf(item)) do   -- (what they didn't take stays with you)
                H.takeFrom(player, x)
                if not H.giveBack(player, x) then loose[#loose + 1] = x end
            end
            local tint = S.tintOf(item)
            H.takeFrom(player, item)
            entry(item, "worn", { loc = loc, tint = tint })
        end
    end
    local left, credited = H.creditFits(record, shell, fits)
    for _, item in ipairs(left) do
        if shell ~= nil and H.toBag(shell, item) then
            entry(item, "carried")
            dataOf(item).ALJEquipId = entries[#entries].id
            bagged = true
        elseif not H.giveBack(player, item) then
            loose[#loose + 1] = item
        end
    end
    for _, item in ipairs(loose) do
        local _, t = J.call(item, "getFullType")
        J.log(string.format("equip: a %s lent to %s had nowhere to go", tostring(t), tostring(record.uid)))
    end
    if shell ~= nil and (bagged or credited > 0) then
        pcall(H.rebuildDeathItems, shell)
        pcall(H.checkpoint, record, shell)
    end
    if #entries > 0 and not addLent(record.uid, key, escort, entries) then
        -- (a worn bag is only its note: unnoted, it's made again for you; the rest is on them and theirs now)
        local _, inventory = J.call(player, "getInventory")
        local kept = {}
        for _, e in ipairs(entries) do
            if e.k == "worn" then
                local made = A.addSaved(inventory, nil, e.t)
                if made ~= nil then
                    if e.tint ~= nil then S.paint(made, e.tint) end
                    sendAdd(inventory, made)
                end
                out.refused = out.refused + 1
            else kept[#kept + 1] = e end
        end
        J.log(string.format("equip: %d thing(s) lent to %s couldn't be noted: they're theirs now", #kept, tostring(record.uid)))
        entries = kept
    elseif #entries > 0 then
        for _, e in ipairs(entries) do
            if e.k == "worn" then pcall(EW.dressNow, record.uid) break end   -- (on them now, not a minute later)
        end
    end
    out.lent = #entries
    out.rounds = credited + withGun
    E.metrics.lent = E.metrics.lent + #entries
    if #entries > 0 then
        J.emit("equipLent", { uid = record.uid, key = key, count = #entries })
        J.log(string.format("equip: %s lent %s %d thing(s) (%d rounds for their guns)", tostring(key), tostring(record.uid), #entries, out.rounds))
    end
    return out
end

-- ---------------------------------------------------------------- taking back
-- The lent item on this body (stamped with the lend's id, a weapon also by its gift number, as a player's of its type, or
-- unless its gift still waits any of its type; a carried thing by type among what came in from a player), or nil.
local function onBody(shell, e, waiting)
    if shell == nil then return nil end
    if e.k == "weapon" then return EK.findWeapon(shell, { id = e.id, n = e.n, t = e.t }, not waiting[tonumber(e.n) or false]) end
    local _, inventory = J.call(shell, "getInventory")
    local byType
    local function scan(container, depth)
        local okItems, items = J.call(container, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local item = items:get(i)
            local d = dataOf(item)
            if tonumber(d.ALJEquipId) == tonumber(e.id) then return item end
            local _, t = J.call(item, "getFullType")
            if byType == nil and t == e.t and d.jimmyTradedIn == true then byType = item end
            if depth < 2 and J.isa(item, "InventoryContainer") then
                local _, inner = J.call(item, "getInventory")
                local found = scan(inner, depth + 1)
                if found ~= nil then return found end
            end
        end
        return nil
    end
    return scan(inventory, 0) or byType
end

-- One of type t out of a saved list (A-Life's shellState weapons or carried): the entry, or nil. A weapon in hand that
-- comes off hands "in hand" to the next one.
local function outOfSaved(list, t)
    if type(list) ~= "table" then return nil end
    for i, w in ipairs(list) do
        if type(w) == "table" and w.type == t then
            table.remove(list, i)
            if w.equipped == true and type(list[1]) == "table" then list[1].equipped = true end
            return w
        end
    end
    return nil
end

-- The memory side of taking back lend e (inside an update): the gift still waiting comes off the list, the weapon we count
-- as theirs is let go, off screen one of its type comes out of what A-Life saved, and on screen in multiplayer a recall
-- goes to the machine running them. Returns { pending = true } (it never reached them), { saved = A-Life's entry }, or {}.
-- to: { dest, by } where it goes once their machine has found it (a take-back waiting on the recall's answer).
function E.forget(memory, e, dormant, to)
    local got = {}
    if e.k == "weapon" then
        local n = tonumber(e.n)
        if n ~= nil and type(memory.jimmyGiftPending) == "table" then
            local left = {}
            for _, g in ipairs(A.pendingGifts(memory)) do
                if g.n == n then got.pending = true else left[#left + 1] = g end
            end
            memory.jimmyGiftPending = #left > 0 and left or nil
        end
        local w = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
        local ours = w ~= nil and ((n ~= nil and tonumber(w.n) == n) or (n == nil and w.fullType == e.t and w.src == "hand"))
        if ours then memory.jimmyWeapon = nil end
        local state = type(memory.shellState) == "table" and memory.shellState or nil
        if dormant and not got.pending then
            got.saved = outOfSaved(state and state.weapons or nil, e.t)
            -- (nothing saved yet: ArmedGuards gave them the one we count as theirs in place of their profile's primary)
            if got.saved == nil and ours and not (state and type(state.weapons) == "table") then got.saved = e.saved or { type = e.t } end
        elseif not dormant and server() then
            local list = type(memory.jimmyEquipRecall) == "table" and memory.jimmyEquipRecall or {}
            local x = { id = e.id, n = n, t = e.t, p = got.pending or nil }
            if to ~= nil and not got.pending then x.to, x.by, x.s = to.dest, to.by, e.saved end
            list[#list + 1] = x
            while #list > E.recallKeep do table.remove(list, 1) end
            memory.jimmyEquipRecall = list
            E.metrics.recalls = E.metrics.recalls + 1
        end
    elseif e.k == "carried" and dormant then
        got.saved = outOfSaved(type(memory.shellState) == "table" and memory.shellState.carried or nil, e.t)
    end
    return got
end

-- Into dest: "player" (their inventory) or "base" (a resident's base stores). The real item when there is one, else made
-- again from saved (A-Life's captureItem state) or as a plain one of the type. Returns true when it went somewhere.
function E.deliver(record, e, item, saved, dest, player)
    if dest == "player" then
        local _, inventory = J.call(player, "getInventory")
        if inventory == nil then return false end
        if e.k == "worn" then   -- (made again as it was lent: the one on them is A-Life's dressing)
            local made = A.addSaved(inventory, nil, e.t)
            if made ~= nil then
                if e.tint ~= nil then S.paint(made, e.tint) end
                sendAdd(inventory, made)
            end
            return made ~= nil
        end
        if item ~= nil then
            if e.k == "weapon" then A.cleanTaken(item) end
            dataOf(item).ALJEquipId = nil
            if e.k == "carried" then dataOf(item).jimmyTradedIn, dataOf(item).ProjectALifeScavenged = nil, nil end
            return H.giveBack(player, item)
        end
        local made = A.addSaved(inventory, saved or (e.k == "weapon" and e.saved or nil), e.t)
        if made ~= nil then sendAdd(inventory, made) end
        return made ~= nil
    end
    if e.k == "weapon" then
        if item ~= nil then A.cleanTaken(item) end
        local w = { type = e.t, saved = saved or e.saved, item = item, ret = true }
        A.overflow(record, { w })
        return w.stored == true
    end
    local ctx = { record = record, items = { { t = e.t } } }
    J.emit("equipToBase", ctx)
    return ctx.done == true
end

-- Take back these lends (ids; nil: all of them) into dest ("player" with player, or "base"). Returns { back, gone }.
-- Nothing reaches dest until the write that ends the lends has gone in: a lend that write didn't end (it lost a race or
-- was refused, or another take-back ended it first) stays on them and in their kit, and nothing is handed over for it,
-- so one lend is never handed back twice. Lent clothes come off their slot in that same write (the event "equipClothes",
-- op "off", on the record being written; Residents/Dress.lua), and reach you after it (op "back").
function E.takeBack(record, ids, dest, player)
    local out = { back = 0, gone = 0 }
    local kit = E.kitOf(record)
    if kit == nil then return out end
    local want = nil
    if ids ~= nil then
        want = {}
        for _, id in ipairs(ids) do if tonumber(id) then want[tonumber(id)] = true end end
    end
    local list = {}
    for _, e in ipairs(kit.items) do if want == nil or want[tonumber(e.id)] then list[#list + 1] = e end end
    if #list == 0 then return out end
    local dormant = record.lifecycle == "dormant"
    local shell = not dormant and H.shellOf(record.uid) or nil
    if not dormant and shell == nil then
        -- (on screen with no body here: nothing to take it off; clothes and, in multiplayer, weapons don't need one)
        for _, e in ipairs(list) do
            if e.k == "carried" or (e.k == "weapon" and not server()) then out.why = "unloaded" return out end
        end
    end
    -- the memory first: the kit entries, their clothes slots, waiting gifts, the weapon we count as theirs, what A-Life
    -- saved off screen, recalls. taken: the entries this write ended (as the record had them), by id.
    local reg = actors()
    local to = { dest = dest, by = dest == "player" and J.playerKey(player) or kit.by }
    local taken, got, pieces, waiting, wrote, fresh, why = {}, {}, {}, {}, false, nil, nil
    local _, inventory = J.call(dest == "player" and player or nil, "getInventory")
    for _ = 1, 2 do
        fresh = reg and reg.read(record.uid)
        if fresh == nil then break end
        local t, g, p = {}, {}, {}
        local res
        res, why = reg.update(record.uid, fresh.revision, function(r)
            t, g, p = {}, {}, {}
            r.memory = type(r.memory) == "table" and r.memory or {}
            local k2 = type(r.memory.jimmyEquip) == "table" and type(r.memory.jimmyEquip.items) == "table" and r.memory.jimmyEquip or nil
            local keep = {}
            for _, e in ipairs(k2 and k2.items or {}) do
                local taking = false
                for _, x in ipairs(list) do if tonumber(x.id) == tonumber(e.id) then taking = true end end
                if taking and e.k == "clothes" then
                    -- (busy: still on them and can come off later; the entry stays, counted neither back nor gone)
                    -- (into: where the piece goes; with none, their base's store)
                    local ctx = { op = "off", record = r, loc = e.loc, t = e.t, key = k2.by, into = inventory }
                    J.emit("equipClothes", ctx)
                    if ctx.busy == true then taking = false
                    elseif ctx.done == true and type(ctx.pieces) == "table" and #ctx.pieces > 0 then p[e.id] = ctx.pieces end
                end
                if taking then
                    t[e.id] = e
                    if e.k ~= "clothes" then g[e.id] = E.forget(r.memory, e, r.lifecycle == "dormant", to) end
                else keep[#keep + 1] = e end
            end
            if k2 ~= nil then
                k2.items = keep
                r.memory.jimmyEquip = #keep > 0 and k2 or nil
            end
        end)
        wrote = res ~= nil
        if wrote then taken, got, pieces = t, g, p break end
    end
    if not wrote then
        J.log(string.format("equip: %s: taking back %d lent thing(s) couldn't be written (%s): they stay lent", tostring(record.uid), #list,
            tostring(why or "no record")))
        out.why = "moving"
        return out
    end
    dormant = fresh.lifecycle == "dormant"
    if dormant then shell = nil end
    -- (a weapon gift still waiting isn't on them: no other of its type is taken for it)
    local applied = tonumber(type(fresh.memory) == "table" and fresh.memory.jimmyGiftApplied or nil) or 0
    for _, g in ipairs(A.pendingGifts(fresh.memory)) do
        if g.n ~= nil and (g.n > applied or (server() and g.srv ~= true)) then waiting[g.n] = true end
    end
    local done, bodyChanged, clothes = {}, false, false
    for _, e in ipairs(list) do
        local te = taken[e.id]
        if te ~= nil and te.k == "clothes" then
            -- (their slot went back to what the profile gives in the write; the piece comes to you, or to their base)
            if pieces[e.id] ~= nil then
                local ctx = { op = "back", record = fresh, pieces = pieces[e.id], key = kit.by, into = inventory }
                J.emit("equipClothes", ctx)
                done[e.id] = ctx.done == true and "back" or "gone"
                clothes = true
            else done[e.id] = "gone" end
        elseif te ~= nil then
            local g = got[e.id] or {}
            local item, saved = nil, g.saved
            if te.k ~= "worn" then   -- (off the body: the real item)
                item = onBody(shell, te, waiting)
                if item ~= nil then
                    if te.k == "weapon" then EK.takeOff(shell, item)
                    else
                        local _, container = J.call(item, "getContainer")
                        J.removeItem(container, item)
                    end
                    bodyChanged = true
                end
            end
            -- (on a body another machine runs: the recall takes it off there, and it comes once that machine has found it;
            -- what the server's copy held waits in E.held until then)
            local remote = te.k == "weapon" and not dormant and server() and got[e.id] ~= nil and g.pending ~= true and saved == nil
            if remote then
                if item ~= nil then E.held[E.heldKey(record.uid, e.id)] = item end
                done[e.id] = "back"
            else
                local have = item ~= nil or saved ~= nil or g.pending == true or (te.k == "weapon" and not dormant and server()) or te.k == "worn"
                if have and E.deliver(fresh, te, item, saved, dest, player) then done[e.id] = "back"
                else done[e.id] = "gone" end
            end
        end
    end
    for _, how in pairs(done) do
        if how == "back" then out.back = out.back + 1 else out.gone = out.gone + 1 end
    end
    for _, e in pairs(taken) do
        if e.k == "worn" then pcall(EW.dressNow, record.uid) break end   -- (off them now, not a minute later)
    end
    if clothes then J.emit("equipClothes", { op = "dressed", uid = record.uid }) end   -- (lent clothes off them now too)
    if shell ~= nil and bodyChanged then
        pcall(H.rebuildDeathItems, shell)
        pcall(H.checkpoint, record, shell)
    end
    E.metrics.back = E.metrics.back + out.back
    E.metrics.gone = E.metrics.gone + out.gone
    if dest == "base" then E.metrics.toBase = E.metrics.toBase + out.back end
    J.log(string.format("equip: %s: %d lent thing(s) back to %s, %d gone", tostring(record.uid), out.back,
        dest == "player" and tostring(J.playerKey(player)) or "their base", out.gone))
    return out
end

-- ---------------------------------------------------------------- recalls and the escort's end
-- Recalls (EquipKit) answered by the machine running them come off; off screen, any not answered took the weapon with them
-- in A-Life's save as they went: one of that type comes out of it. Dead: dropped. A recall with somewhere to go (to: a
-- take-back) hands the weapon over now: found (the answer's f), the server copy's item (E.held) or one made again, worn
-- and loaded as their machine had it (the answer's s); not found, nothing comes and the lender is told. When the lender
-- is offline it waits (ready), a resident's goes to their base.
E.held = E.held or {}
function E.heldKey(uid, id) return tostring(uid) .. "#" .. tostring(id) end

-- One take-back's weapon on its way (x: the recall, with x.missing or x.s / x.fromClient). Returns true when it's settled.
function E.handOver(record, x)
    local key = E.heldKey(record.uid, x.id)
    local item = E.held[key]
    E.held[key] = nil
    if x.missing then
        local lender = J.playerByKey(x.by)
        if lender ~= nil then J.notice(lender, "IGUI_ALJ_Equip_RecallMissing", J.nameArg(record, lender, J.t("IGUI_ALJ_Common_Someone"))) end
        E.metrics.gone = E.metrics.gone + 1
        J.log(string.format("equip: %s no longer had the %s taken back", tostring(record.uid), tostring(x.t)))
        return true
    end
    if item ~= nil and x.fromClient then A.cleanTaken(item, x.s, true) end
    local dest, player = x.to, nil
    if dest == "player" then
        player = J.playerByKey(x.by)
        if player == nil then
            if not EK.resident(record) then E.held[key] = item return false end
            dest = "base"
        end
    end
    if E.deliver(record, { k = "weapon", t = x.t, saved = x.s }, item, x.s, dest, player) then return true end
    E.held[key] = item
    return false
end

function E.settleRecalls(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or type(memory.jimmyEquipRecall) ~= "table" then return false end
    local acked = {}
    for _, a in ipairs(type(memory.jimmyEquipRecalled) == "table" and memory.jimmyEquipRecalled or {}) do
        local id = EK.recalledId(a)
        if id ~= nil then acked[id] = type(a) == "table" and a or true end
    end
    local changed = false
    for _, r in ipairs(memory.jimmyEquipRecall) do
        if type(r) ~= "table" or acked[tonumber(r.id)] or r.ready or record.lifecycle ~= "active" then changed = true end
    end
    if not changed then return false end
    local reg = actors()
    local todo = {}
    local wrote = reg.update(record.uid, record.revision, function(r)
        todo = {}
        local keep = {}
        for _, x in ipairs(type(r.memory.jimmyEquipRecall) == "table" and r.memory.jimmyEquipRecall or {}) do
            if type(x) == "table" then
                local ack = acked[tonumber(x.id)]
                if x.ready then todo[#todo + 1] = x
                elseif ack ~= nil then
                    if x.to ~= nil then
                        if type(ack) == "table" and ack.f == false then x.missing = true
                        elseif type(ack) == "table" and type(ack.s) == "table" then x.s, x.fromClient = ack.s, true end
                        todo[#todo + 1] = x
                    end
                elseif r.lifecycle == "dormant" then
                    -- (p: it was still waiting when taken back, so it most likely never reached them: what they saved is theirs)
                    local saved = x.p ~= true and outOfSaved(type(r.memory.shellState) == "table" and r.memory.shellState.weapons or nil, x.t) or nil
                    if x.to ~= nil then
                        if saved ~= nil then x.s, x.fromClient = saved, nil else x.missing = true end
                        todo[#todo + 1] = x
                    end
                elseif r.lifecycle == "active" then keep[#keep + 1] = x
                else E.held[E.heldKey(r.uid, x.id)] = nil end   -- (dead: on their body)
            end
        end
        r.memory.jimmyEquipRecall = #keep > 0 and keep or nil
    end) ~= nil
    if not wrote then return false end
    local waiting = {}
    for _, x in ipairs(todo) do
        local ok, settled = pcall(E.handOver, record, x)
        if not ok then J.log("equip: handing a weapon back failed: " .. tostring(settled)) end
        if ok and not settled then x.ready = true waiting[#waiting + 1] = x end
    end
    if #waiting > 0 then
        local fresh = reg.read(record.uid)
        if fresh ~= nil then
            reg.update(record.uid, fresh.revision, function(r)
                local list = type(r.memory.jimmyEquipRecall) == "table" and r.memory.jimmyEquipRecall or {}
                for _, x in ipairs(waiting) do list[#list + 1] = x end
                r.memory.jimmyEquipRecall = list
            end)
        end
    end
    return true
end

-- The lender, when online and within E.nearTiles of them; else nil.
function E.lenderNear(record, key)
    local player = J.playerByKey(key)
    if player == nil then return nil end
    local okX, px = J.call(player, "getX")
    local okY, py = J.call(player, "getY")
    local x, y = J.xy(record.worldPosition)
    if not (okX and okY) or x == nil or (x - px) ^ 2 + (y - py) ^ 2 > E.nearTiles ^ 2 then return nil end
    return player
end

-- One record's kit at the minute: dead, nothing comes back (it's on the body); an escort seen marks the kit; off it for
-- E.graceHours, it comes back (E.autoReturn): to the lender when near, a resident's to their base, anyone else's waits.
-- Returns "back", "base", "waiting" or nil.
function E.watch(record, hours)
    local kit = E.kitOf(record)
    if kit == nil then return nil end
    local reg = actors()
    if record.lifecycle == "dead" then
        reg.update(record.uid, record.revision, function(r) r.memory.jimmyEquip, r.memory.jimmyEquipRecall = nil, nil end)
        J.log(string.format("equip: %s died with %d lent thing(s) on them", tostring(record.uid), #kit.items))
        return nil
    end
    local escorting = EK.escorting(record, kit.by)
    if escorting then
        if kit.escort ~= true or kit.endedAt ~= nil then
            reg.update(record.uid, record.revision, function(r)
                if type(r.memory.jimmyEquip) == "table" then r.memory.jimmyEquip.escort, r.memory.jimmyEquip.endedAt = true, nil end
            end)
        end
        return nil
    end
    if kit.escort ~= true or not E.autoReturn() then return nil end
    if kit.endedAt == nil then
        reg.update(record.uid, record.revision, function(r)
            if type(r.memory.jimmyEquip) == "table" then r.memory.jimmyEquip.endedAt = hours end
        end)
        return nil
    end
    if hours - (tonumber(kit.endedAt) or hours) < E.graceHours then return nil end
    local player = E.lenderNear(record, kit.by)
    local res
    if player ~= nil then
        res = E.takeBack(record, nil, "player", player)
        -- (refused, or nothing came: no notice, or one that's always refused would tell you every minute)
        if res.why == nil and res.back > 0 then
            J.notice(player, "IGUI_ALJ_Equip_AutoBack", J.nameArg(record, player, J.t("IGUI_ALJ_Common_Someone")), tostring(res.back))
            E.metrics.auto = E.metrics.auto + 1
        end
        return "back"
    end
    if EK.resident(record) then
        res = E.takeBack(record, nil, "base")
        local lender = J.playerByKey(kit.by)
        if res.why == nil and res.back > 0 then
            if lender ~= nil then J.notice(lender, "IGUI_ALJ_Equip_AutoBase", J.nameArg(record, lender, J.t("IGUI_ALJ_Common_Someone")), tostring(res.back)) end
            E.metrics.auto = E.metrics.auto + 1
        end
        return "base"
    end
    return "waiting"
end

-- Every game minute: kits watched (E.watch) and recalls settled. Scans only while kits may be out (E.maybeLent: true at
-- start, after a lend, and once a game hour). Returns how many came back.
E.maybeLent = true
function E.tick(hours)
    hours = tonumber(hours) or J.worldHours()
    if E.rescanAt == nil or hours >= E.rescanAt or hours < E.rescanAt - E.rescanHours then
        E.maybeLent, E.rescanAt = true, hours + E.rescanHours
    end
    if not E.maybeLent then return 0 end
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    local found = {}
    pcall(reg.each, function(r)
        local m = type(r) == "table" and type(r.memory) == "table" and r.memory or nil
        if m and (m.jimmyEquip ~= nil or m.jimmyEquipRecall ~= nil) then found[#found + 1] = r.uid end
    end)
    local n = 0
    for _, uid in ipairs(found) do
        local record = reg.read(uid)
        if record ~= nil then
            pcall(E.settleRecalls, record)
            record = reg.read(uid)
            if record ~= nil and enabled() then
                local ok, res = pcall(E.watch, record, hours)
                if ok and (res == "back" or res == "base") then n = n + 1 end
            end
        end
    end
    E.maybeLent = #found > 0
    return n
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() then return end
        local ok, err = pcall(E.tick)
        if not ok then J.log("equip: the minute's check failed: " .. tostring(err)) end
    end)
end

-- ---------------------------------------------------------------- the window's commands
local function send(player, command, data)
    if J.isMultiplayer() then J.reply(player, command, data)
    elseif J.GiftWindow and type(J.GiftWindow.receive) == "function" then J.GiftWindow.receive(command, data) end
end
E.send = send

-- Give and take in one go (take first: a slot or a hand freed for what comes in). Returns the window's result.
function E.exchange(player, record, giveIds, takeIds)
    local ok, why = E.check(player, record)
    if not ok then return { ok = false, why = why } end
    local res = { ok = true, lent = 0, back = 0, gone = 0, keptWeapons = 0 }
    if type(takeIds) == "table" and #takeIds > 0 then
        local t = E.takeBack(record, takeIds, "player", player)
        res.back, res.gone = t.back, t.gone
        record = actors().read(record.uid) or record
    end
    local items = H.itemsById(player, giveIds)
    if #items > 0 then
        local g = E.give(player, record, items)
        res.lent, res.keptWeapons, res.refused, res.why = g.lent, g.kept, g.refused, g.why
    end
    return res
end

J.command("equipQuote", function(player, args)
    if not enabled() or type(args) ~= "table" then return end
    if args.ask == true then pcall(H.keepTalking, player, args.uid) end
    send(player, "equipQuote", E.quote(player, args.uid))
end)

J.command("equipDo", function(player, args)
    if not enabled() or type(args) ~= "table" then return end
    local reg = actors()
    local record = reg and reg.read(args.uid)
    pcall(H.keepTalking, player, args.uid)
    local ok, res = pcall(E.exchange, player, record, args.give, args.take)
    if not ok then J.log("equip failed: " .. tostring(res)) res = { ok = false, why = "unknown" } end
    res.uid, res.quote = args.uid, E.quote(player, args.uid)
    send(player, "equipDone", res)
end)

-- Return kit: everything back to you.
J.command("equipReturn", function(player, args)
    if not enabled() or type(args) ~= "table" then return end
    local reg = actors()
    local record = reg and reg.read(args.uid)
    pcall(H.keepTalking, player, args.uid)
    local res
    local okCheck, why = E.check(player, record)
    if not okCheck then res = { ok = false, why = why }
    else
        local ok, t = pcall(E.takeBack, record, nil, "player", player)
        if not ok then J.log("equip: return failed: " .. tostring(t)) t = { back = 0, gone = 0 } end
        res = { ok = true, lent = 0, back = t.back, gone = t.gone, all = true }
    end
    res.uid, res.quote = args.uid, E.quote(player, args.uid)
    send(player, "equipDone", res)
end)

J.addInstaller("equip", function()
    -- "Gear up for this." (EquipKit's choices): the window opens, as "Let's trade." opens the Trade window. Too far still
    -- opens it (the window says to come closer); not yours: they say so.
    J.talkAnswer("equip_open", 24, function(ctx)
        if not enabled() or not J.isAuthority() or ctx.record == nil or not EK.ids[tostring(ctx.intent)] then return nil end
        local ok, why = E.check(ctx.player, ctx.record)
        if not ok and why ~= "far" then return J.t(why == "not_yours" and "IGUI_ALJ_Equip_AnswerNo" or "IGUI_ALJ_Equip_AnswerBusy"), "equip_no" end
        send(ctx.player, "equipOpen", { uid = ctx.record.uid, name = J.nameArg(ctx.record, ctx.player, J.t("IGUI_ALJ_Common_Someone")) })
        return J.t("IGUI_ALJ_Equip_Answer"), "equip"
    end)
end)

return E
