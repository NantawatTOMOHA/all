-- Armory service: donated weapons and ammo per outpost. Written by Donations and
-- hand gifts; used by Sieges (defenders fight with the best of it; ammo is spent;
-- fallen defenders' weapons are lost) and handed out to guards: each gun is
-- assigned to one garrison member (memory.jimmyWeapon = { fullType, rounds }),
-- whose loadout the ArmedGuards feature swaps when they spawn.
--   armory[siteId] = { guns = { { t = fullType, uid = holder?, m = melee picked for a resident? }, ... },
--                      melee = { fullType, ... }, ammo = n }

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
local J = ProjectALifeJimmy
local GW = J.GiftWorth

local A = { KEY = "ProjectALifeJimmy.Armory", ammoPerGun = 5, roundsPerGuard = 15 }
J.ArmoryService = A

function A.data()
    local data = ModData.getOrCreate(A.KEY)
    data.sites = type(data.sites) == "table" and data.sites or {}
    return data
end

function A.of(siteId)
    local sites = A.data().sites
    local row = sites[siteId]
    if type(row) ~= "table" then
        row = { guns = {}, melee = {}, ammo = 0 }
        sites[siteId] = row
    end
    row.guns = type(row.guns) == "table" and row.guns or {}
    for i, gun in ipairs(row.guns) do
        if type(gun) ~= "table" then row.guns[i] = { t = tostring(gun) } end   -- older saves: plain strings
    end
    row.melee = type(row.melee) == "table" and row.melee or {}
    row.ammo = tonumber(row.ammo) or 0
    return row
end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- A real weapon type: not empty, "none" or A-Life's bare hands (its plan's melee when there's none).
local function real(t) return type(t) == "string" and t ~= "" and t ~= "none" and t ~= "Base.BareHands" end
A.real = real

-- An item as A-Life saves it (ShellState.captureItem: condition, parts, loaded rounds), or nil.
function A.capture(item)
    local state = ProjectALife and ProjectALife.ShellState
    if item == nil or state == nil or type(state.captureItem) ~= "function" then return nil end
    local ok, saved = pcall(state.captureItem, item)
    return ok and type(saved) == "table" and saved or nil
end

-- Into an inventory: the item as A-Life saved it (ShellState.createItem), else a plain one of the type. The item, or nil.
function A.addSaved(inventory, saved, fullType)
    local state = ProjectALife and ProjectALife.ShellState
    if inventory == nil then return nil end
    if type(saved) == "table" and state and type(state.createItem) == "function" then
        local okMade, made = pcall(state.createItem, saved)
        local okAdd, added = false, nil
        if okMade and made ~= nil then okAdd, added = J.call(inventory, "AddItem", made) end
        if okAdd and added ~= nil then return made end
    end
    local ok, made = J.call(inventory, "AddItem", fullType)
    return ok and made or nil
end

-- The rounds loaded in a saved weapon (captureItem's ammo).
local function loadedOf(saved)
    return math.max(0, math.floor(tonumber(type(saved) == "table" and saved.ammo or nil) or 0))
end

-- The weapon we count as theirs (memory.jimmyWeapon): its type, the spare rounds that came with it, and the rounds loaded
-- in it (a gift as the player had it, a store weapon as the store had it). ArmedGuards plans both for a spawn with
-- nothing saved.
function A.ours(fullType, rounds, saved, extra)
    local loaded = loadedOf(saved)
    local out = { fullType = fullType, rounds = math.max(0, math.floor(tonumber(rounds) or 0)), loaded = loaded > 0 and loaded or nil }
    for k, v in pairs(type(extra) == "table" and extra or {}) do out[k] = v end
    return out
end

-- A-Life's own plan for a record (profileId: plan them with that profile instead), leaving out our weapon and
-- disarm keys (ArmedGuards and Intimidation change the plan for those), the clothes given from a store (Residents'
-- Clothes.lua) and the bags lent to wear (HandGifts/EquipWear.lua): a profile copy frozen from this plan must not keep them. nil when A-Life can't plan them.
function A.plan(record, profileId)
    local hydrator = ProjectALife and ProjectALife.ProfileHydrator
    if type(record) ~= "table" or hydrator == nil or type(hydrator.plan) ~= "function" then return nil end
    local memory = {}
    for k, v in pairs(type(record.memory) == "table" and record.memory or {}) do memory[k] = v end
    memory.jimmyWeapon, memory.jimmyDisarmed, memory.jimmyEquip = nil, nil, nil
    if type(memory.jimmyResident) == "table" and memory.jimmyResident.clothes ~= nil then
        local resident = {}
        for k, v in pairs(memory.jimmyResident) do resident[k] = v end
        resident.clothes = nil
        memory.jimmyResident = resident
    end
    local ok, plan = pcall(hydrator.plan, { uid = record.uid, profileId = profileId or record.profileId, memory = memory })
    return ok and type(plan) == "table" and plan or nil
end

-- The weapons their profile issues them (what they carry while A-Life has none saved): { { type, slot } }, or nil when
-- A-Life can't plan them.
function A.planned(record)
    local plan = A.plan(record)
    if plan == nil then return nil end
    local weapons = type(plan.weapons) == "table" and plan.weapons or {}
    local out = {}
    for _, slot in ipairs({ "primary", "secondary", "melee" }) do
        if real(weapons[slot]) then out[#out + 1] = { type = weapons[slot], slot = slot } end
    end
    return out
end

-- Gifts waiting for someone to go off screen (A.pendGift), oldest first: { { fullType, kind, n, saved, rounds, src, rep,
-- repDone } } (n: the gift's number, from 0.4.4; saved / rounds: a store weapon's state and rounds; src "store" / "hand";
-- rep: the store weapon it replaces, A.storeRep; repDone: that one is dealt with). (One gift on its own is how 0.4.1's
-- first build saved it.)
function A.pendingGifts(memory)
    local p = type(memory) == "table" and memory.jimmyGiftPending or nil
    if type(p) ~= "table" then return {} end
    if type(p.fullType) == "string" then return { { fullType = p.fullType, kind = p.kind } } end
    local out = {}
    for _, g in ipairs(p) do
        if type(g) == "table" and type(g.fullType) == "string" then
            out[#out + 1] = { fullType = g.fullType, kind = g.kind, n = tonumber(g.n), saved = copy(g.saved), rounds = tonumber(g.rounds),
                srv = g.srv == true or nil, src = g.src, rep = type(g.rep) == "table" and copy(g.rep) or nil, repDone = g.repDone == true or nil }
        end
    end
    return out
end

-- Is the weapon we gave them (memory.jimmyWeapon) the last gift still waiting (A.pendGift marks it pending)? 0.4.1's
-- first build left it unmarked beside its single waiting gift: there it's that gift when the types match.
function A.oursWaiting(memory)
    local weapon = type(memory) == "table" and type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
    if weapon == nil then return false end
    if weapon.pending == true then return true end
    local p = memory.jimmyGiftPending
    return type(p) == "table" and type(p.fullType) == "string" and p.fullType == weapon.fullType
end

-- ---------------------------------------------------------------- store weapons going back (multiplayer)
-- A store weapon handed to someone a client runs (Residents' M.handOver) replaces the store weapon they had: the gift
-- carries rep = { t, n } (A.storeRep), the client takes that one off as it puts the new one in their hands (A.applyLive)
-- and says what it took (jimmyGiftReturned, a client key: { { n, s = its state or false } }), the server's own copy of
-- the body does the same (applyServerCopy), and the server keeps a return record per gift, memory.jimmyReturns =
-- { { n = the new gift's number, t = the type going back, nt = the new type, saved = the store's state of it, h, srv, k } }
-- (srv: what the server's copy took, or false when it had none). A.resolveReturns closes each record once and hands the
-- weapon back (A.overflow, "weaponsReturned": into the base's Weapons store).

-- The return records, or an empty list.
function A.returnsOf(memory)
    local list = type(memory) == "table" and type(memory.jimmyReturns) == "table" and memory.jimmyReturns or nil
    local out = {}
    for _, r in ipairs(list or {}) do if type(r) == "table" and tonumber(r.n) and real(r.t) then out[#out + 1] = r end end
    return out
end

-- What their client said it took off for gift n: its state, false (it had none), or nil (no word yet).
function A.ackOf(memory, n)
    local list = type(memory) == "table" and type(memory.jimmyGiftReturned) == "table" and memory.jimmyGiftReturned or {}
    for _, e in ipairs(list) do
        if type(e) == "table" and tonumber(e.n) == n then
            if type(e.s) == "table" then return e.s end
            return false
        end
    end
    return nil
end

-- The store weapon a new pick from the stores replaces: the weapon we count as theirs when the armory's list says the
-- store issued it to them ({ t, uid } in the site's guns: only store picks write those, never a hand-over) and it isn't
-- marked a hand-over. { t, n = its gift's number (the client's stamp), saved = its state while that gift still waits },
-- or nil (nothing of the store's: their own weapons are never touched).
function A.storeRep(memory, row, uid)
    local w = type(memory) == "table" and type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
    if w == nil or not real(w.fullType) or (w.src ~= nil and w.src ~= "store") or type(row) ~= "table" then return nil end
    for _, g in ipairs(type(row.guns) == "table" and row.guns or {}) do
        if type(g) == "table" and g.uid == uid and g.t == w.fullType then
            local n, saved = tonumber(w.n), nil
            for _, p in ipairs(n and A.pendingGifts(memory) or {}) do if p.n == n then saved = p.saved end end
            return { t = w.fullType, n = n, saved = saved }
        end
    end
    return nil
end

-- What changed in what they carry since A-Life last saved them (memory.shellState, written only as they go off screen or
-- at a checkpoint): memory.jimmyOwnSeen = { sig, add = { types }, gone = { types } }, good while the saved list is
-- still the one it was written against (sig). Gifts that went into their hands on screen (add) and store weapons that
-- went back (gone), so the People sheet doesn't drop them, or show them, until the next capture.
local function weaponsSig(memory)
    local state = type(memory.shellState) == "table" and memory.shellState or nil
    if not (state and type(state.weapons) == "table") then return "-" end
    local parts = {}
    for _, w in ipairs(state.weapons) do parts[#parts + 1] = type(w) == "table" and tostring(w.type) .. (w.equipped == true and "*" or "") or "?" end
    return #parts .. ":" .. table.concat(parts, ",")
end

function A.noteOwn(memory, field, t)
    if type(memory) ~= "table" or not real(t) then return end
    local sig = weaponsSig(memory)
    local d = memory.jimmyOwnSeen
    if type(d) ~= "table" or d.sig ~= sig or type(d.add) ~= "table" or type(d.gone) ~= "table" then d = { sig = sig, add = {}, gone = {} } end
    local list = d[field]
    if #list < 8 then list[#list + 1] = t end
    memory.jimmyOwnSeen = d
end

-- Their own weapons, not the one we gave them (memory.jimmyWeapon): what A-Life saved for them
-- (memory.shellState.weapons), or with nothing saved what their profile issues (less the primary, which ArmedGuards
-- swaps for ours); and gifts still waiting to go in (A.pendGift), theirs from then. Nothing for someone held up and
-- disarmed. Since that save (A.noteOwn): gifts that went into their hands on screen count, store weapons that went back
-- don't, and one on its way back (an open return record) doesn't either: the list stays the same from one refresh to the
-- next while they stand there. { { type, slot } }.
function A.ownWeapons(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if memory.jimmyDisarmed == true then return {} end
    local weapon = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
    local ours = weapon and weapon.fullType or nil
    local waiting = A.oursWaiting(memory)   -- ours is a gift still waiting: not in the saved list yet
    local out = {}
    local function drop(t)
        for i, w in ipairs(out) do if w.type == t then table.remove(out, i) return true end end
        return false
    end
    local state = type(memory.shellState) == "table" and memory.shellState or nil
    if state and type(state.weapons) == "table" then
        local skip = not waiting and ours or nil
        for _, w in ipairs(state.weapons) do
            if type(w) == "table" and real(w.type) then
                if skip ~= nil and w.type == skip then skip = nil   -- (one of that type is ours)
                else out[#out + 1] = { type = w.type, slot = w.slot } end
            end
        end
    else
        for _, w in ipairs(A.planned(record) or {}) do
            if not (ours ~= nil and w.slot == "primary") then out[#out + 1] = w end
        end
    end
    local seen = type(memory.jimmyOwnSeen) == "table" and memory.jimmyOwnSeen or nil
    if seen and seen.sig == weaponsSig(memory) then
        for _, t in ipairs(type(seen.gone) == "table" and seen.gone or {}) do drop(t) end
        for _, t in ipairs(type(seen.add) == "table" and seen.add or {}) do
            if real(t) and t ~= ours then out[#out + 1] = { type = t, slot = "primary" } end
        end
    end
    local gifts = A.pendingGifts(memory)
    for i, g in ipairs(gifts) do
        if real(g.fullType) and not (waiting and i == #gifts and g.fullType == ours) then out[#out + 1] = { type = g.fullType, slot = "primary" } end
    end
    for _, r in ipairs(A.returnsOf(memory)) do drop(r.t) end   -- (on its way back to the stores)
    return out
end

-- Armed, as far as the armory goes: a weapon we gave them, or one of their own (a recruit keeps theirs). Someone held
-- up and disarmed has nothing until we arm them.
function A.armed(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    return type(memory.jimmyWeapon) == "table" or #A.ownWeapons(record) > 0
end

-- The index in list of the saved weapon match picks (the one they hold first), or nil.
local function pick(list, match)
    local found
    for i, w in ipairs(list) do
        if type(w) == "table" and match(w) and (found == nil or (w.equipped == true and list[found].equipped ~= true)) then found = i end
    end
    return found
end

-- How many weapons A-Life saves and puts back (ShellState.maximumWeapons): past that, the last are gone.
local function maxWeapons()
    local state = ProjectALife and ProjectALife.ShellState
    return math.max(1, math.floor(state and tonumber(state.maximumWeapons) or 8))
end

-- Give a record's memory a weapon (kind "gun" with rounds, or "melee"): it's their main weapon from their next spawn.
-- A-Life saves a despawning NPC's weapons and ammo (memory.shellState) and puts those back in place of the fresh
-- loadout on every spawn, so the new weapon goes into that list in place: into the primary slot (where ArmedGuards puts
-- it too), first, in their hands. What it replaces comes off: the weapon we gave them before (memory.jimmyWeapon), or
-- with none of ours in the list, what's in the primary slot. Everything else they carry stays (the profile's secondary
-- and melee aren't issued twice; a gift kept beside their own primary is what the next store pick replaces).
-- opts.saved: the new weapon's own state (A-Life's captureItem of the store item: condition, parts, loaded rounds).
-- opts.keep: nothing comes off (a gift; an outpost guard's armory gun: no store to put it in).
-- opts.own: it's one of their own (a waiting gift settled for someone freed since): needs a saved list (see below).
-- opts.planned: A.planned(record), for a saved list with nothing saved.
-- opts.replace: with keep, the one store weapon of this type comes off their saved list (a store pick waiting for them,
-- A.settleGift): only that type, never their primary in its place; returned { type, saved, ret, replaced } (none found:
-- nothing). opts.src: "store" / "hand", kept on the weapon we count as theirs (A.storeRep).
-- Spare rounds (reserve.primary) stay on them: A-Life keeps them for the slot, not the gun, so whatever gun is in their
-- hands uses them (the on-screen swap leaves them too). Ours for a gun go on top.
-- A-Life puts back 8 weapons at most: past that the last one comes off too (overflow), keep or not.
-- With nothing saved, ArmedGuards gives them the weapon in place of the profile's primary. That primary isn't an item
-- they own (it's issued again whenever ours is gone: freed, ArmedGuards off), so nothing of theirs comes off; ours does,
-- by type, with its rounds. When that would lose something (the store weapon's own state, a gift beside an earlier
-- one, a gift that's theirs with none of ours) and A-Life can plan them, they get a saved list of the profile's
-- secondary and melee (not its primary, as ArmedGuards; for a gift that's theirs its primary too: with none of ours
-- ArmedGuards leaves them that primary, and A-Life puts back a saved list in place of all it issues) and what's kept,
-- with ours first; the rounds stay A-Life's issue (ArmedGuards: ours). Someone held up and disarmed with nothing saved
-- gets a saved list of just ours: else the profile's secondary and melee, taken from them, would come back with it.
-- Only for dormant NPCs: one on screen (or spawning) would have its old weapons saved again (see A.pendGift).
-- Returns what came off, { { type, saved = A-Life's saved state or nil, rounds = n or nil, overflow = true or nil } }.
function A.giveWeapon(memory, fullType, rounds, kind, opts)
    opts = type(opts) == "table" and opts or {}
    local off = {}
    for _, w in ipairs(A.settleGift(memory, opts.planned) or {}) do off[#off + 1] = w end   -- gifts still waiting go in first
    rounds = math.max(0, math.floor(tonumber(rounds) or 0))
    local before = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
    local state = type(memory.shellState) == "table" and memory.shellState or nil
    local saved = state and type(state.weapons) == "table"
    local built = false
    if memory.jimmyDisarmed == true and not saved then
        state = state or { version = 1 }
        state.weapons, state.reserve = {}, nil
        memory.shellState = state
    elseif not saved and type(opts.planned) == "table"
            and (type(opts.saved) == "table" or opts.own == true or (opts.keep == true and before ~= nil and real(before.fullType))) then
        local list = {}
        for _, w in ipairs(opts.planned) do
            if type(w) == "table" and (w.slot ~= "primary" or opts.own == true) and real(w.type) then list[#list + 1] = { type = w.type, slot = w.slot } end
        end
        if before ~= nil and real(before.fullType) then
            if opts.keep == true then table.insert(list, 1, { type = before.fullType, slot = "primary" })
            else off[#off + 1] = { type = before.fullType, rounds = math.max(0, math.floor(tonumber(before.rounds) or 0)) } end
        end
        state = state or { version = 1 }
        state.weapons = list
        memory.shellState = state
        built = true
    end
    local entry = type(opts.saved) == "table" and copy(opts.saved) or {}
    entry.type, entry.slot, entry.equipped = fullType, "primary", true
    if state and type(state.weapons) == "table" then
        local list = {}
        for _, w in ipairs(state.weapons) do list[#list + 1] = w end
        if opts.keep ~= true and not built then
            local i = before and real(before.fullType) and pick(list, function(w) return w.type == before.fullType end) or nil
            if i == nil then i = pick(list, function(w) return w.slot == "primary" and real(w.type) end) end
            if i then
                off[#off + 1] = { type = list[i].type, saved = list[i] }
                table.remove(list, i)
            end
        elseif opts.replace ~= nil and not built then
            local i = pick(list, function(w) return w.type == opts.replace end)
            if i then
                off[#off + 1] = { type = list[i].type, saved = list[i], ret = true, replaced = true }
                table.remove(list, i)
            end
        end
        for _, w in ipairs(list) do if type(w) == "table" then w.equipped = false end end
        table.insert(list, 1, entry)   -- (first: A-Life puts back 8 at most)
        while #list > maxWeapons() do
            local w = table.remove(list)
            off[#off + 1] = { type = type(w) == "table" and w.type or nil, saved = type(w) == "table" and w or nil, overflow = true }
        end
        state.weapons = list
        local reserve = type(state.reserve) == "table" and state.reserve or nil
        if reserve then reserve.primaryCapacity, reserve.primaryKind = nil, nil end   -- (read again from the gun in hand)
        if kind == "gun" and built and rounds > 0 then
            -- (a saved list made here: A-Life restores exactly these spare rounds, and the saved gun brings its loaded
            -- ones; left to the plan, the spare rounds were what's left of R + L after filling a magazine, often none. With
            -- none given the plan's issue stays: a saved reserve would also zero the profile's secondary's rounds)
            reserve = { primary = rounds }
            state.reserve = reserve
        elseif kind == "gun" and rounds > 0 then
            reserve = reserve or {}
            reserve.primary = (tonumber(reserve.primary) or 0) + rounds
            state.reserve = reserve
        end
        if reserve then reserve.equippedSlot = "primary" end
    elseif opts.keep ~= true and before and real(before.fullType) then
        off[#off + 1] = { type = before.fullType, rounds = math.max(0, math.floor(tonumber(before.rounds) or 0)) }
    end
    memory.jimmyWeapon = A.ours(fullType, rounds, opts.saved, { src = opts.src })
    memory.jimmyDisarmed = nil   -- held up and disarmed once: armed again
    return off
end

-- A weapon handed to someone another machine runs (MP: on screen, their AI on a player's client), or who's spawning.
-- That machine writes their saved weapons (its reports, the checkpoint, the capture as they go off screen), so an edit
-- here would be undone and the gift gone at their next spawn. It's ours from now (memory.jimmyWeapon, marked pending:
-- the armory counts them armed) and waits in memory.jimmyGiftPending, after any gift already waiting, until they're off
-- screen (A.settleGift). A disarmed flag stays until then. Taking weapons off them (Intimidation's disarm) drops these too.
-- Each gift has a number (memory.jimmyGiftSeq): the machine running them puts it in their hands now (A.applyLive) and
-- writes back the last number it did (jimmyGiftApplied), and those come off the list without going in twice
-- (A.settleApplied). extra: { saved = the item's state (a store weapon), rounds = rounds for a gun, src = "store" / "hand",
-- rep = the store weapon it replaces (A.storeRep: a return record is opened for it, A.resolveReturns) }.
function A.pendGift(memory, fullType, kind, extra)
    extra = type(extra) == "table" and extra or {}
    local gifts = A.pendingGifts(memory)
    local n = (tonumber(memory.jimmyGiftSeq) or 0) + 1
    memory.jimmyGiftSeq = n
    local gift = { fullType = fullType, kind = kind, n = n, saved = copy(extra.saved), rounds = tonumber(extra.rounds), src = extra.src }
    local rep = type(extra.rep) == "table" and real(extra.rep.t) and extra.rep or nil
    if rep then
        gift.rep = { t = rep.t, n = tonumber(rep.n) }
        local returns = A.returnsOf(memory)
        returns[#returns + 1] = { n = n, t = rep.t, nt = fullType, saved = copy(rep.saved), h = J.worldHours() }
        memory.jimmyReturns = returns
    end
    gifts[#gifts + 1] = gift
    memory.jimmyGiftPending = gifts
    memory.jimmyWeapon = A.ours(fullType, extra.rounds, extra.saved, { pending = true, src = extra.src, n = n })
    A.maybeLive = true
end

-- Is a numbered gift in their hands for good? Single player: the machine running them put it there (its number is up to
-- jimmyGiftApplied). A multiplayer server keeps its own copy of the NPC's shell, which A-Life saves as they go off screen
-- (dehydrate, checkpoints), checks their hits against and shows other players, so there it's in once the server's copy
-- has it (g.srv) and, while they're on screen, their client's too (else it would never reach the hands they fight with).
local function inHand(g, applied, dormant)
    if g.n == nil then return false end
    if type(isServer) == "function" and isServer() == true then return g.srv == true and (g.n <= applied or dormant == true) end
    return g.n <= applied
end

-- Gifts in their hands for good (inHand) come off the waiting list, as a hand-over straight into someone's hands does
-- (HandGifts' equip): they're armed, and when the newest gift is among them and it was the weapon we count as ours, it's
-- no longer waiting. A-Life saves what they carry as they go off screen, so settling one of these as well would give it
-- twice. dormant: they're off screen. On screen the ones in their hands that stay theirs beside ours are noted for the
-- People sheet until A-Life saves them again (A.noteOwn; not one a later store pick replaces). Returns true when any
-- came off.
function A.settleApplied(memory, dormant)
    if type(memory) ~= "table" or memory.jimmyGiftPending == nil then return false end
    local applied = tonumber(memory.jimmyGiftApplied) or 0
    local gifts = A.pendingGifts(memory)
    local newest = gifts[#gifts]
    local ours = A.oursWaiting(memory)
    local replaced = {}
    for _, g in ipairs(gifts) do if type(g.rep) == "table" and tonumber(g.rep.n) then replaced[tonumber(g.rep.n)] = true end end
    local left, any = {}, false
    for _, g in ipairs(gifts) do
        if inHand(g, applied, dormant) then
            any = true
            if dormant ~= true and not (ours and g == newest) and not replaced[g.n] then A.noteOwn(memory, "add", g.fullType) end
        else left[#left + 1] = g end
    end
    if not any then return false end
    memory.jimmyGiftPending = #left > 0 and left or nil
    if ours and newest ~= nil and inHand(newest, applied, dormant) then   -- (else ours is still waiting, or one handed in since)
        memory.jimmyWeapon = A.ours(newest.fullType, newest.rounds, newest.saved, { src = newest.src, n = newest.n })
    end
    memory.jimmyDisarmed = nil
    return true
end

-- Can a saved list of their weapons be had? A-Life saved one; or one can be made: they're disarmed (just ours), or
-- A-Life can plan them (planned: A.planned(record)).
local function listable(memory, planned)
    return memory.jimmyDisarmed == true or type(planned) == "table"
        or (type(memory.shellState) == "table" and type(memory.shellState.weapons) == "table")
end

-- Would A.settleGift put a waiting gift in now? With no saved list to be had (listable: A-Life can't plan them, so they
-- can't spawn either), only when the last gift is ours (A.oursWaiting): nothing but ours goes in without one
-- (ArmedGuards). Freed since (none of ours) or with one of ours carried already, they wait until A-Life can plan them
-- again: carried as ours, a freed person's gift would take their profile's primary's place for good.
function A.settleable(memory, planned)
    if type(memory) ~= "table" or memory.jimmyGiftPending == nil then return false end
    return listable(memory, planned) or A.oursWaiting(memory)
end

-- The gifts waiting (A.pendGift) into their saved weapons, oldest first, beside what they have (giveWeapon keep). Only
-- while they're off screen (dormant). The one we count as ours stays what it was: the last gift, or a weapon handed
-- over since; freed since (none of ours), each is one of theirs. With nothing saved and no saved list to be had
-- (A-Life can't plan them, so they can't spawn either), only the last goes in, carried as ours (ArmedGuards), when it's
-- ours already; the rest keep waiting until A-Life can plan them again, and all of them do for someone freed or with
-- one of ours carried (A.settleable: nothing changes).
-- A store pick that replaces the store weapon they had (g.rep, multiplayer: M.handOver) takes that one off their saved
-- list as it goes in (giveWeapon replace) and hands it back (ret: A.overflow), its return record closed (A.closeReturn).
-- planned: A.planned(record), for giveWeapon with nothing saved. Returns what came off (past A-Life's 8, and store
-- weapons going back), or nil when nothing went in.
function A.settleGift(memory, planned)
    A.settleApplied(memory, true)   -- (already in their hands: never twice)
    if not A.settleable(memory, planned) then return nil end
    local off = A.resolveReturns(memory, "dormant")   -- (taken off a body already: back now)
    local gifts = {}
    for _, g in ipairs(A.pendingGifts(memory)) do if real(g.fullType) then gifts[#gifts + 1] = g end end
    local before = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon or nil
    local waiting = A.oursWaiting(memory)
    memory.jimmyGiftPending = nil
    if not listable(memory, planned) then   -- (ours is the last gift: A.settleable)
        local last = table.remove(gifts)
        if #gifts > 0 then memory.jimmyGiftPending = gifts end
        memory.jimmyWeapon = last and A.ours(last.fullType, last.rounds, last.saved, { src = last.src, n = last.n }) or nil
        -- (nothing saved: the store weapon it replaces was only ever planned through ArmedGuards, and is no more)
        local w = last and A.closeReturn(memory, last, nil, true) or nil
        if w then off[#off + 1] = w end
        return off
    end
    local own = before == nil
    if waiting then memory.jimmyWeapon = nil end   -- (that one is in the list below)
    for _, g in ipairs(gifts) do
        local rep = A.openRep(memory, g)
        local hadList = type(memory.shellState) == "table" and type(memory.shellState.weapons) == "table"
        local entry
        for _, w in ipairs(A.giveWeapon(memory, g.fullType, g.rounds or 0, g.kind, { keep = true, own = own, planned = planned, saved = g.saved,
                replace = rep and rep.t or nil, src = g.src })) do
            if w.replaced then entry = w else off[#off + 1] = w end
        end
        local w = rep and A.closeReturn(memory, g, entry, not hadList) or nil
        if w then off[#off + 1] = w end
    end
    local list = type(memory.shellState) == "table" and type(memory.shellState.weapons) == "table" and memory.shellState.weapons or nil
    if before ~= nil then
        memory.jimmyWeapon = { fullType = before.fullType, rounds = before.rounds, loaded = before.loaded, src = before.src, n = before.n }
        local i = not waiting and list and pick(list, function(w) return w.type == before.fullType end) or nil
        if i then   -- (handed over since, straight into their hands: it stays there)
            local w = table.remove(list, i)
            for _, x in ipairs(list) do if type(x) == "table" then x.equipped = false end end
            w.equipped = true
            table.insert(list, 1, w)
        end
    else memory.jimmyWeapon = nil end
    return off
end

-- Someone's outpost (a site id), if they belong to one: residents and an outpost's own guards.
function A.siteOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if memory.outpostId ~= nil then return memory.outpostId end
    if type(memory.encounter) == "string" and string.sub(memory.encounter, 1, 8) == "outpost:" then return string.sub(memory.encounter, 9) end
    return nil
end

-- A gun, for the armory's lists: what the item is (ranged), else by A-Life's slot (a weapon it picked up has none).
local function isGun(w)
    local item
    if type(instanceItem) == "function" and real(w.type) then
        local ok, made = pcall(instanceItem, w.type)
        item = ok and made or nil
    end
    local okR, ranged = J.call(item, "isRanged")
    if okR and ranged ~= nil then return ranged == true end
    return not (type(w.saved) == "table" and w.saved.slot == "melee")
end

-- What came off past A-Life's 8 saved weapons (giveWeapon overflow), or a store weapon going back (ret), into an
-- outpost's armory: not lost.
function A.takeBack(siteId, off)
    local n = 0
    for _, w in ipairs(type(off) == "table" and off or {}) do
        if (w.overflow or w.ret) and not w.stored and real(w.type) then
            if isGun(w) then A.addGun(siteId, w.type) else A.addMelee(siteId, w.type) end
            w.stored = true
            n = n + 1
        end
    end
    return n
end

-- What came off someone past A-Life's 8 saved weapons (giveWeapon overflow): a resident's goes into their base's
-- Weapons store as it was (the event "weaponsOverflow": Residents; queued until the store is loaded); an outpost's
-- (or a resident's whose base has no Weapons store) into its armory; anyone else's is gone, as it would be in A-Life.
-- A store weapon going back (ret: A.resolveReturns, A.settleGift's replacement) goes the same way ("weaponsReturned").
-- Returns how many were kept.
function A.overflow(record, off)
    local list, back = {}, {}
    for _, w in ipairs(type(off) == "table" and off or {}) do
        if type(w) == "table" and real(w.type) then
            if w.ret then back[#back + 1] = w elseif w.overflow then list[#list + 1] = w end
        end
    end
    if #list == 0 and #back == 0 then return 0 end
    if #list > 0 then J.emit("weaponsOverflow", { record = record, weapons = list }) end
    if #back > 0 then J.emit("weaponsReturned", { record = record, weapons = back }) end
    local all = {}
    for _, w in ipairs(list) do all[#all + 1] = w end
    for _, w in ipairs(back) do all[#all + 1] = w end
    local kept = 0
    for _, w in ipairs(all) do if w.stored then kept = kept + 1 end end
    local siteId = A.siteOf(record)
    if siteId ~= nil then kept = kept + A.takeBack(siteId, all) end
    for _, w in ipairs(all) do
        if not w.stored then
            J.log(string.format(w.ret and "armory: %s: the store's %s had nowhere to go back to" or "armory: %s carries 8 weapons; a %s is gone",
                tostring(type(record) == "table" and record.uid), tostring(w.type)))
        end
    end
    for _, w in ipairs(back) do
        if w.stored then
            A.metrics.returned = (A.metrics.returned or 0) + 1
            J.log(string.format("armory: %s: the store's %s went back (gift #%s)", tostring(type(record) == "table" and record.uid), tostring(w.type), tostring(w.n)))
        end
    end
    return kept
end

function A.addGun(siteId, fullType) local row = A.of(siteId) row.guns[#row.guns + 1] = { t = tostring(fullType) } end
function A.addMelee(siteId, fullType) local row = A.of(siteId) row.melee[#row.melee + 1] = tostring(fullType) end
function A.addAmmo(siteId, n) local row = A.of(siteId) row.ammo = row.ammo + (tonumber(n) or 0) end

local function score(fullType)
    local combat = ProjectALife and ProjectALife.OfflineCombat
    if combat and type(combat.weaponScore) == "function" then
        local ok, value = pcall(combat.weaponScore, fullType)
        if ok and tonumber(value) then return value end
    end
    return 3
end
A.score = score

-- The best weapons for n defenders: guns while there's ammo for them, then melee.
-- Returns a list of { fullType, gun = bool, score } (length <= n), best first.
function A.issue(siteId, n)
    if type(A.data().sites[siteId]) ~= "table" then return {} end
    local row, out = A.of(siteId), {}
    local guns = {}
    for _, g in ipairs(row.guns) do guns[#guns + 1] = { fullType = g.t, gun = g.m ~= true, score = score(g.t), uid = g.uid } end
    table.sort(guns, function(a, b) return a.score > b.score end)
    local loaded = math.floor(row.ammo / A.ammoPerGun)
    for i = 1, math.min(#guns, loaded) do out[#out + 1] = guns[i] end
    local melee = {}
    for _, t in ipairs(row.melee) do melee[#melee + 1] = { fullType = t, gun = false, score = score(t) } end
    table.sort(melee, function(a, b) return a.score > b.score end)
    for _, m in ipairs(melee) do out[#out + 1] = m end
    while #out > n do table.remove(out) end
    return out
end

-- After a fight: spend ammo for the guns used, and lose the weapons of the dead.
function A.settle(siteId, issued, lostWeapons)
    if type(A.data().sites[siteId]) ~= "table" then return end
    local row = A.of(siteId)
    local gunsUsed = 0
    for _, w in ipairs(issued or {}) do if w.gun then gunsUsed = gunsUsed + 1 end end
    row.ammo = math.max(0, row.ammo - gunsUsed * A.ammoPerGun)
    for _, w in ipairs(lostWeapons or {}) do
        if w.gun then
            for i, g in ipairs(row.guns) do if g.t == w.fullType then table.remove(row.guns, i) break end end
        else
            for i, t in ipairs(row.melee) do if t == w.fullType then table.remove(row.melee, i) break end end
        end
    end
end

-- Hand guns to guards: each unassigned gun goes to a living, off-screen garrison member
-- without one; guns whose holder is dead or gone are lost (they dropped it where they fell).
-- A resident with weapons of their own keeps them (A.armed); an outpost's own guards carry the donated gun as their
-- main weapon, and the weapons A-Life saved for them stay (giveWeapon keep: there's no store to put one in). With
-- nothing saved yet, the gun takes the place of the primary their profile issues (ArmedGuards, as always).
function A.assign(siteId)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" or type(A.data().sites[siteId]) ~= "table" then return 0 end
    local row, tag = A.of(siteId), "outpost:" .. tostring(siteId)
    local guards, holding = {}, {}
    pcall(actors.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        if memory and memory.encounter == tag and record.lifecycle ~= "dead" then
            guards[#guards + 1] = record
            if type(memory.jimmyWeapon) == "table" then holding[record.uid] = memory.jimmyWeapon.fullType
            elseif record.lifecycle ~= "dormant" then holding[record.uid] = false   -- on screen or spawning: next time (see giveWeapon)
            elseif memory.jimmyResident ~= nil and A.armed(record) then holding[record.uid] = false end
        end
    end)
    local keep = {}
    for _, g in ipairs(row.guns) do
        if g.uid == nil or holding[g.uid] == g.t then keep[#keep + 1] = g end
    end
    row.guns = keep
    table.sort(guards, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    local given = 0
    for _, g in ipairs(row.guns) do
        if g.uid == nil then
            for _, guard in ipairs(guards) do
                if holding[guard.uid] == nil then
                    local rounds = math.min(row.ammo, A.roundsPerGuard)
                    local off
                    local ok = actors.update(guard.uid, guard.revision, function(r)
                        r.memory = type(r.memory) == "table" and r.memory or {}
                        off = A.giveWeapon(r.memory, g.t, rounds, "gun", { keep = true })
                    end) ~= nil
                    if ok then
                        g.uid, holding[guard.uid] = guard.uid, g.t
                        row.ammo = row.ammo - rounds
                        given = given + 1
                        A.overflow(guard, off)   -- (past A-Life's 8 saved weapons: back into the armory)
                    end
                    break
                end
            end
        end
    end
    return given
end

-- ---------------------------------------------------------------- waiting gifts into their hands now
-- A multiplayer server can't reach an NPC a client runs, so a weapon handed to someone on screen, or taken from a base's
-- Weapons store, waited until they went off screen: at a base its players never left that was never (a Steam report,
-- 2026-09-29: "I have to log off and get back in for the change to take effect"). The machine running them puts it in
-- their hands instead, as a hand-over to someone it runs does (HandGifts' equip).

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- A weapon just put in a shell's inventory, into their hands: A-Life's slot, guns allowed (1.3.14 bars them for a
-- profile that lists none), A-Life's mark for Gael Gun Store (whose scan leaves NPC guns alone only when marked;
-- nothing without that mod), selected and shown, with its rounds for a gun.
function A.ready(shell, item, kind, rounds)
    local slot = kind == "gun" and "primary" or "melee"
    local _, data = J.call(item, "getModData")
    if type(data) == "table" then data.ProjectALifeWeaponSlot = slot end
    if kind == "gun" then J.allowFirearms(shell) end
    local gael = ProjectALife and ProjectALife.GaelGunStoreAdapter
    if gael and type(gael.stamp) == "function" then pcall(gael.stamp, item) end
    local weapons, animations = ProjectALife and ProjectALife.Weapons, ProjectALife and ProjectALife.Animations
    if weapons and type(weapons.select) == "function" then pcall(weapons.select, shell, item, slot) end
    rounds = math.floor(tonumber(rounds) or 0)
    if kind == "gun" and rounds > 0 and weapons and type(weapons.addReserve) == "function" then pcall(weapons.addReserve, shell, slot, rounds) end
    if animations and type(animations.refreshWeapon) == "function" then pcall(animations.refreshWeapon, shell, false) end
end

-- ---------------------------------------------------------------- rounds for the guns they carry
-- Ammo handed over (a gift, a trade) used to go in their bag, or with no outpost nowhere at all; A-Life never reloads from
-- the bag: a gun's spare rounds are its reserve for the gun's slot (Weapons.addReserve, saved as shellState.reserve), as
-- its own scavenging credits a box it picks up. So a gun handed over with a box of its rounds was empty, and they fought
-- with whatever melee weapon hit hardest (a broken stick too).

-- The guns they carry, the one in their hands first, each once: { { type, slot } } (slot "primary" or "secondary").
-- From the body this machine has (shell), the weapon we count as theirs, gifts still waiting, and A-Life's saved weapons.
-- Only guns whose ammo can be read (GiftWorth.ammoOf): what a box is checked against.
function A.gunsOf(record, shell)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local out, seen = {}, {}
    local function add(t, slot)
        if real(t) and not seen[t] and GW.ammoOf(t) ~= nil then
            seen[t] = true
            out[#out + 1] = { type = t, slot = slot == "secondary" and "secondary" or "primary" }
        end
    end
    local weapons = ProjectALife and ProjectALife.Weapons
    local function slotOf(item)
        local ok, slot = false, nil
        if weapons and type(weapons.slot) == "function" then ok, slot = pcall(weapons.slot, item) end
        return ok and slot or nil
    end
    if shell ~= nil then
        local okC, held = false, nil
        if weapons and type(weapons.current) == "function" then okC, held = pcall(weapons.current, shell) end
        local _, t = J.call(okC and held or nil, "getFullType")
        if t ~= nil then add(t, slotOf(held)) end
        local _, inventory = J.call(shell, "getInventory")
        local okI, items = J.call(inventory, "getItems")
        local _, size = J.call(okI and items or nil, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local item = items:get(i)
            local _, weapon = J.call(item, "IsWeapon")
            local _, it = J.call(item, "getFullType")
            if weapon == true and it ~= nil then add(it, slotOf(item)) end
        end
    end
    local ours = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon.fullType or nil
    if ours ~= nil then add(ours, "primary") end
    local gifts = A.pendingGifts(memory)
    for i = #gifts, 1, -1 do if gifts[i].kind == "gun" then add(gifts[i].fullType, "primary") end end
    local state = type(memory.shellState) == "table" and type(memory.shellState.weapons) == "table" and memory.shellState.weapons or {}
    for _, pass in ipairs({ true, false }) do
        for _, w in ipairs(state) do
            if type(w) == "table" and (w.equipped == true) == pass then add(w.type, w.slot) end
        end
    end
    return out
end

-- Does an ammo item fit one of these guns (GiftWorth.fitStep: its own round, box or carton, and with Guns of Marz's
-- framework its whole calibre family)? The gun, and the rounds it's worth to it (a box its round count); nil if none.
function A.fitFor(guns, item)
    local _, fullType = J.call(item, "getFullType")
    if fullType == nil then return nil end
    local roundKey = GW.roundKey(item)
    for _, gun in ipairs(type(guns) == "table" and guns or {}) do
        local ammo = GW.ammoOf(gun.type)
        local step = ammo and GW.fitStep(fullType, roundKey, ammo) or nil
        if step ~= nil then
            local n = step == "carton" and GW.rounds(fullType) or GW.stepRounds(fullType, ammo, step)
            return gun, math.max(1, math.floor(tonumber(n) or 1))
        end
    end
    return nil
end

-- A numbered gift still waiting for this gun that no machine has put in their hands yet: rounds given with it go with it,
-- so both the machine running them and a server's own copy add them as it goes in (A.ready).
local function waitingFor(memory, gunType)
    local applied = tonumber(memory.jimmyGiftApplied) or 0
    local p = type(memory.jimmyGiftPending) == "table" and memory.jimmyGiftPending or nil
    if p == nil or type(p.fullType) == "string" then return nil end
    for i = #p, 1, -1 do
        local g = p[i]
        if type(g) == "table" and g.fullType == gunType and tonumber(g.n) and tonumber(g.n) > applied and not g.srv then return g end
    end
    return nil
end

-- Rounds waiting for the machine running them (MP: their client; or anyone spawning): { { n, slot, rounds, srv } },
-- numbered from memory.jimmyAmmoSeq like the waiting gifts. The machine running them adds them to the body's spare rounds
-- (A.applyRounds, from A.liveTick) and writes back the last number (jimmyAmmoApplied, a client key); a multiplayer server
-- adds them to its own copy too (g.srv). They come off the list once in for good (as gifts: A.settleRounds); off screen
-- before any machine had them, into their saved spare rounds.
function A.pendingRounds(memory)
    local p = type(memory) == "table" and type(memory.jimmyAmmoPending) == "table" and memory.jimmyAmmoPending or {}
    local out = {}
    for _, g in ipairs(p) do
        if type(g) == "table" and tonumber(g.n) and (tonumber(g.rounds) or 0) > 0 then
            out[#out + 1] = { n = tonumber(g.n), slot = g.slot == "secondary" and "secondary" or "primary",
                rounds = math.floor(tonumber(g.rounds)), srv = g.srv == true or nil }
        end
    end
    return out
end

function A.pendRounds(memory, slot, rounds)
    local list = A.pendingRounds(memory)
    local n = (tonumber(memory.jimmyAmmoSeq) or 0) + 1
    memory.jimmyAmmoSeq = n
    list[#list + 1] = { n = n, slot = slot == "secondary" and "secondary" or "primary", rounds = rounds }
    memory.jimmyAmmoPending = list
    A.maybeLive = true
end

-- Rounds into A-Life's spare rounds for a gun they carry (gun: from A.gunsOf): a gift still waiting for that gun carries
-- them; else onto the body when this machine runs it (single player); else on screen or spawning they wait for the
-- machine running them (A.pendRounds: a multiplayer server's edits to its own copy or to their saved state are written
-- over by that client's checkpoint); else off screen into their saved spare rounds (shellState.reserve), or with nothing
-- saved onto the weapon we count as theirs (ArmedGuards plans its rounds). Returns true when credited.
function A.addRounds(record, gun, rounds, shell)
    rounds = math.floor(tonumber(rounds) or 0)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if type(record) ~= "table" or type(gun) ~= "table" or rounds <= 0 or actors == nil then return false end
    local fresh = actors.read(record.uid)
    if fresh == nil or fresh.lifecycle == "dead" then return false end
    local memory = type(fresh.memory) == "table" and fresh.memory or {}
    if fresh.lifecycle ~= "dormant" and waitingFor(memory, gun.type) ~= nil then
        return actors.update(fresh.uid, fresh.revision, function(r)
            local g = waitingFor(r.memory, gun.type)
            if g then g.rounds = (tonumber(g.rounds) or 0) + rounds end
            if type(r.memory.jimmyWeapon) == "table" and r.memory.jimmyWeapon.fullType == gun.type then
                r.memory.jimmyWeapon.rounds = (tonumber(r.memory.jimmyWeapon.rounds) or 0) + rounds
            end
        end) ~= nil
    end
    local mp = type(isServer) == "function" and isServer() == true
    local weapons = ProjectALife and ProjectALife.Weapons
    if shell ~= nil and not mp and fresh.lifecycle == "active" and weapons and type(weapons.addReserve) == "function" then
        return pcall(weapons.addReserve, shell, gun.slot, rounds) == true
    end
    if fresh.lifecycle ~= "dormant" then
        return actors.update(fresh.uid, fresh.revision, function(r)
            r.memory = type(r.memory) == "table" and r.memory or {}
            A.pendRounds(r.memory, gun.slot, rounds)
        end) ~= nil
    end
    local state = type(memory.shellState) == "table" and memory.shellState or nil
    local ours = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon.fullType == gun.type
    if not (state and type(state.weapons) == "table") and not ours then return false end
    return actors.update(fresh.uid, fresh.revision, function(r)
        local s = type(r.memory.shellState) == "table" and r.memory.shellState or nil
        if s and type(s.weapons) == "table" then
            s.reserve = type(s.reserve) == "table" and s.reserve or {}
            s.reserve[gun.slot] = (tonumber(s.reserve[gun.slot]) or 0) + rounds
        elseif type(r.memory.jimmyWeapon) == "table" then
            r.memory.jimmyWeapon.rounds = (tonumber(r.memory.jimmyWeapon.rounds) or 0) + rounds
        end
    end) ~= nil
end

-- Waiting rounds (A.pendRounds) not on this body yet onto it, oldest first. Returns the last number in.
function A.applyRounds(shell, memory, applied)
    applied = tonumber(applied) or tonumber(type(memory) == "table" and memory.jimmyAmmoApplied) or 0
    local weapons = ProjectALife and ProjectALife.Weapons
    if shell == nil or weapons == nil or type(weapons.addReserve) ~= "function" then return applied end
    local top = applied
    for _, g in ipairs(A.pendingRounds(memory)) do
        if g.n > applied then
            if not pcall(weapons.addReserve, shell, g.slot, g.rounds) then break end
            top = g.n
        end
    end
    return top
end

-- Waiting rounds in for good (inHand, as gifts) come off the list; off screen, any no machine had go into their saved spare
-- rounds (else with nothing saved onto the weapon we count as theirs). Returns true when the list changed.
function A.settleRounds(memory, dormant)
    if type(memory) ~= "table" or memory.jimmyAmmoPending == nil then return false end
    local applied = tonumber(memory.jimmyAmmoApplied) or 0
    local left, changed = {}, false
    for _, g in ipairs(A.pendingRounds(memory)) do
        if inHand(g, applied, dormant) then changed = true
        elseif dormant == true then
            local s = type(memory.shellState) == "table" and type(memory.shellState.weapons) == "table" and memory.shellState or nil
            if s then
                s.reserve = type(s.reserve) == "table" and s.reserve or {}
                s.reserve[g.slot] = (tonumber(s.reserve[g.slot]) or 0) + g.rounds
            elseif type(memory.jimmyWeapon) == "table" then
                memory.jimmyWeapon.rounds = (tonumber(memory.jimmyWeapon.rounds) or 0) + g.rounds
            end
            changed = true
        else left[#left + 1] = g end
    end
    if changed then memory.jimmyAmmoPending = #left > 0 and left or nil end
    return changed
end

-- The store weapon a gift replaces (g.rep) on this body, or nil: the item stamped with that gift's number (A.applyLive),
-- else one of its type, the active or held one first and one with no stamp before another gift's; never one stamped as
-- handed over by a player (ALJGiftHand), so a player's gift of the same type stays. A-Life's saved state keeps no mod
-- data, so after a trip off screen a player's gift or their own weapon of that type has no stamp either: with two or
-- more unstamped ones of the type nothing tells the store's apart and none comes off (the store's stays with them
-- rather than a player's gift or their own going to the store).
local function replacedItem(shell, inventory, rep)
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local _, held = J.call(shell, "getPrimaryHandItem")
    local weapons = ProjectALife and ProjectALife.Weapons
    local active
    if weapons and type(weapons.current) == "function" then
        local ok, it = pcall(weapons.current, shell)
        active = ok and it or nil
    end
    local n = tonumber(rep.n)
    local best, bestScore, plain = nil, nil, 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, t = J.call(item, "getFullType")
        local _, data = J.call(item, "getModData")
        data = type(data) == "table" and data or {}
        if n ~= nil and tonumber(data.ALJGiftN) == n then return item end
        if t == rep.t and data.ALJGiftHand ~= true then
            if data.ALJGiftN == nil then plain = plain + 1 end
            local score = (data.ALJGiftN == nil and 2 or 0) + ((item == active or item == held) and 1 or 0)
            if best == nil or score > bestScore then best, bestScore = item, score end
        end
    end
    if plain > 1 then return nil end
    return best
end

-- Off this body: out of both hands, out of the inventory.
local function takeOff(shell, inventory, item)
    local _, primary = J.call(shell, "getPrimaryHandItem")
    if primary == item then J.call(shell, "setPrimaryHandItem", nil) end
    local _, secondary = J.call(shell, "getSecondaryHandItem")
    if secondary == item then J.call(shell, "setSecondaryHandItem", nil) end
    J.removeItem(inventory, item)
end

-- The gifts waiting for them (A.pendGift) not in their hands yet, into their hands on this shell, oldest first (a store
-- weapon as the store had it). A store pick that replaces the store weapon they had (g.rep, not g.repDone) takes that
-- one off as it goes in (replacedItem; a chain A, B, C in one pass ends with C, A and B both off), so it can go back to
-- the stores. Each gift is stamped with its number (ALJGiftN; a player's hand-over also ALJGiftHand). Gifts from before
-- numbers (0.4.3 and older) wait to go off screen as before. Returns the number of the last one in
-- (memory.jimmyGiftApplied when none went in), and what came off: { { n = the new gift's number, s = the state taken
-- off or false when there was none, item } }.
function A.applyLive(shell, memory)
    local applied = tonumber(type(memory) == "table" and memory.jimmyGiftApplied) or 0
    local _, inventory = J.call(shell, "getInventory")
    if inventory == nil then return applied, {} end
    local top, taken = applied, {}
    for _, g in ipairs(A.pendingGifts(memory)) do
        if g.n ~= nil and g.n > applied and real(g.fullType) then
            local rep = type(g.rep) == "table" and real(g.rep.t) and not g.repDone and g.rep or nil
            local old = rep and replacedItem(shell, inventory, rep) or nil
            local item = A.addSaved(inventory, g.saved, g.fullType)
            if item == nil then break end   -- (the rest wait: next minute)
            if rep then
                local state = old and A.capture(old) or nil
                if old then takeOff(shell, inventory, old) end
                taken[#taken + 1] = { n = g.n, s = old and (state or { type = rep.t }) or false, item = old }
            end
            local _, data = J.call(item, "getModData")
            if type(data) == "table" then
                data.ALJGiftN = g.n
                if g.src == "hand" then data.ALJGiftHand = true end
            end
            A.ready(shell, item, g.kind, g.rounds)
            top = g.n
        end
    end
    return top, taken
end

-- What their client says it took off (jimmyGiftReturned), merged with what it just took, the last A.ackKeep kept; and
-- entries no gift waits on any more (none waiting with that number, or the server dealt with it: repDone) dropped.
A.ackKeep = 8
function A.acksAfter(memory, taken)
    local live = {}
    for _, g in ipairs(A.pendingGifts(memory)) do if type(g.rep) == "table" and not g.repDone then live[g.n] = true end end
    local out, changed = {}, false
    for _, e in ipairs(type(memory.jimmyGiftReturned) == "table" and memory.jimmyGiftReturned or {}) do
        if type(e) == "table" and live[tonumber(e.n)] then out[#out + 1] = { n = tonumber(e.n), s = e.s } else changed = true end
    end
    for _, t in ipairs(taken or {}) do
        out[#out + 1] = { n = t.n, s = t.s }
        changed = true
    end
    while #out > A.ackKeep do table.remove(out, 1) end
    return out, changed
end

-- Every game minute where NPCs run (single player: the game; multiplayer: each client, for its own): their waiting gifts
-- into their hands, and the last number written back (jimmyGiftApplied: a client key, which its report carries to the
-- server, Relay), with the store weapons that came off (jimmyGiftReturned, a client key too). Returns how many NPCs got one.
A.metrics = A.metrics or { live = 0, settledLive = 0 }
A.metrics.returned = A.metrics.returned or 0
function A.liveTick()
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" or type(registry.updateTransient) ~= "function" then return 0 end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local record = registry.read(uid)
        local memory = record and type(record.memory) == "table" and record.memory or nil
        local waiting = memory and (memory.jimmyGiftPending ~= nil or memory.jimmyAmmoPending ~= nil or memory.jimmyGiftReturned ~= nil)
        local shell = waiting and record.lifecycle == "active" and shellOf(uid) or nil
        if shell ~= nil then
            local before = tonumber(memory.jimmyGiftApplied) or 0
            local top, taken = before, {}
            if memory.jimmyGiftPending ~= nil then top, taken = A.applyLive(shell, memory) end
            local acks, acksChanged = A.acksAfter(memory, taken)
            local roundsBefore = tonumber(memory.jimmyAmmoApplied) or 0
            local roundsTop = memory.jimmyAmmoPending ~= nil and A.applyRounds(shell, memory) or roundsBefore
            if top > before or roundsTop > roundsBefore or acksChanged then
                registry.updateTransient(uid, record.revision, function(r)
                    r.memory = type(r.memory) == "table" and r.memory or {}
                    if top > before then r.memory.jimmyGiftApplied = top end
                    if roundsTop > roundsBefore then r.memory.jimmyAmmoApplied = roundsTop end
                    if acksChanged then r.memory.jimmyGiftReturned = #acks > 0 and acks or nil end
                end)
                if top > before or roundsTop > roundsBefore then
                    n = n + 1
                    A.metrics.live = A.metrics.live + 1
                end
                if top > before then J.log(string.format("armory: %s: a waiting gift is in their hands now (up to #%d)", tostring(uid), top)) end
                for _, t in ipairs(taken) do
                    J.log(string.format("armory: %s: the store weapon gift #%d replaces came off them (%s)", tostring(uid), t.n, t.item and "found" or "none on them"))
                end
                if roundsTop > roundsBefore then J.log(string.format("armory: %s: rounds handed over are in their spare rounds now (up to #%d)", tostring(uid), roundsTop)) end
                if roundsTop > roundsBefore then J.emit("roundsApplied", { uid = uid, shell = shell }) end
            end
        end
    end
    return n
end

-- What the server's own copy of a body took off (applyServerCopy), the item itself, until its return record closes:
-- moved into the store as it is (A.cleanTaken), its mod data and all (Guns of Marz's fire mode and round kind, which
-- A-Life's captureItem doesn't keep). Lost on a restart: the record's saved state goes back then.
A.taken = A.taken or {}

-- A multiplayer server: numbered gifts not yet in the server's own copy of an on-screen NPC's shell go in (A.applyLive
-- on that copy), marked g.srv so they go in once; the store weapon each replaces comes off that copy too, its return
-- record told what came off (srv: its state, or false). Returns true when any did.
local function applyServerCopy(uid, record, actors)
    local shell = record.lifecycle == "active" and shellOf(uid) or nil
    if shell == nil then return false end
    local todo, rounds = {}, {}
    for _, g in ipairs(A.pendingGifts(record.memory)) do if g.n ~= nil and not g.srv then todo[#todo + 1] = g end end
    for _, g in ipairs(A.pendingRounds(record.memory)) do if not g.srv then rounds[#rounds + 1] = g end end
    if #todo == 0 and #rounds == 0 then return false end
    local top, taken = 0, {}
    if #todo > 0 then top, taken = A.applyLive(shell, { jimmyGiftPending = todo, jimmyGiftApplied = 0 }) end
    local roundsTop = #rounds > 0 and A.applyRounds(shell, { jimmyAmmoPending = rounds }, 0) or 0
    if top <= 0 and roundsTop <= 0 then return false end
    local byN = {}
    for _, t in ipairs(taken) do
        local key = tostring(uid) .. "#" .. tostring(t.n)
        local had = A.taken[key]
        if had == nil or t.item ~= nil then A.taken[key] = { item = t.item, s = t.s } end   -- (a second try finds nothing: the first one stands)
        byN[t.n] = A.taken[key]
    end
    return actors.update(uid, record.revision, function(r)
        for _, g in ipairs(type(r.memory.jimmyGiftPending) == "table" and r.memory.jimmyGiftPending or {}) do
            if type(g) == "table" and tonumber(g.n) and tonumber(g.n) <= top then g.srv = true end
        end
        for _, ret in ipairs(type(r.memory.jimmyReturns) == "table" and r.memory.jimmyReturns or {}) do
            local t = type(ret) == "table" and byN[tonumber(ret.n)] or nil
            if t and ret.srv == nil then ret.srv, ret.k = t.s, tostring(uid) .. "#" .. tostring(ret.n) end
        end
        for _, g in ipairs(type(r.memory.jimmyAmmoPending) == "table" and r.memory.jimmyAmmoPending or {}) do
            if type(g) == "table" and tonumber(g.n) and tonumber(g.n) <= roundsTop and not g.srv then g.srv = true end
        end
    end) ~= nil
end

-- The real item the server's copy took off, ready for a store: our and A-Life's marks of a weapon in someone's hands off
-- (active, slot, our gift stamps; A-Life's issued-condition and break-on-drop marks stay, as its own drops keep them),
-- and, when their client said how it was (fromClient), its condition and rounds as their client had them.
function A.cleanTaken(item, saved, fromClient)
    local _, data = J.call(item, "getModData")
    if type(data) == "table" then
        data.ProjectALifeActiveWeapon, data.ProjectALifeWeaponSlot = nil, nil
        data.ALJGiftN, data.ALJGiftHand = nil, nil
    end
    if fromClient == true and type(saved) == "table" then
        if tonumber(saved.condition) then J.call(item, "setCondition", math.max(0, math.floor(saved.condition))) end
        if tonumber(saved.ammo) then
            J.call(item, "setCurrentAmmoCount", math.max(0, math.floor(saved.ammo)))
            if saved.containsClip ~= nil then J.call(item, "setContainsClip", saved.containsClip == true) end
            if saved.roundChambered ~= nil then J.call(item, "setRoundChambered", saved.roundChambered == true) end
            if saved.jammed ~= nil then J.call(item, "setJammed", saved.jammed == true) end
        end
    end
    return item
end

-- A return record's way back: { type, saved (the best state: their client's, else the server copy's, else the saved
-- list's entry, else the store's), ret, n, item (the server copy's real item), fromClient }.
local function backOf(r, state, ack)
    local taken = type(r.srv) == "table" and r.k ~= nil and A.taken[r.k] or nil
    return { type = r.t, saved = state, ret = true, n = r.n, item = taken and taken.item or nil, fromClient = type(ack) == "table" or nil }
end

local function tbl(v) return type(v) == "table" and v or nil end

-- The open return record for a waiting gift (its rep), or nil.
function A.openRep(memory, g)
    if type(g) ~= "table" or type(g.rep) ~= "table" or g.repDone or not real(g.rep.t) then return nil end
    for _, r in ipairs(A.returnsOf(memory)) do if tonumber(r.n) == g.n then return g.rep end end
    return nil
end

-- A gift with a return record went into their saved list off screen (A.settleGift): the record closes. Back: the saved
-- list's entry giveWeapon took off (entry), else what a body took (their client's word, the server copy's), else with
-- no saved list before (virtual: the store weapon was only ever planned) one as the store had it. Nothing found: it
-- isn't on them, nothing goes back (a weapon lost rather than one doubled). Returns the way back, or nil.
function A.closeReturn(memory, g, entry, virtual)
    local found, keep = nil, {}
    for _, r in ipairs(A.returnsOf(memory)) do
        if found == nil and tonumber(r.n) == g.n then found = r else keep[#keep + 1] = r end
    end
    if found == nil then return nil end
    memory.jimmyReturns = #keep > 0 and keep or nil
    local ack = A.ackOf(memory, found.n)
    local state = tbl(ack) or tbl(found.srv) or (entry and entry.saved) or nil
    local back
    if state ~= nil then back = backOf(found, state, state == tbl(ack) and ack or nil)
    elseif virtual then back = backOf(found, found.saved, nil)
    else J.log(string.format("armory: the store's %s (gift #%d) wasn't on them off screen: nothing goes back", tostring(found.t), found.n)) end
    if found.k ~= nil then A.taken[found.k] = nil end
    return back
end

-- Close the return records that can be closed (each exactly once: the record goes as it's handed back, and the gift is
-- marked repDone so no body takes another off for it). how: "active" (on screen), "dormant" or "dead".
--   dead       back only what a body took (their client's word or the server copy's), else it lies with them
--   no server copy had the new one yet (srv nil) and the gift still waits: wait (off screen A.settleGift replaces it in
--              their saved list); the gift gone: off screen the saved list is looked at (below), on screen after
--              A.returnWaitHours nothing goes back
--   the server copy had it (srv set): back once their client says (ack), they're off screen, or the gift is gone. Not
--              on a timer while the gift still waits: their client (or the next one to run them) still has the old one
--              and takes it off as the gift goes in; marked repDone first, it would keep it beside the new one while
--              the store got it back too
--   a disarm kept it on their client's word alone (A.dropUnapplied: r.ack): back from that
-- Off screen with no body's word and no server copy's (srv nil), one of that type in their saved list (not in hand, not
-- the new type) is the store's still: it comes off the list and goes back. (srv false: the server copy found none on
-- them; A-Life's saved list keeps no stamps, so one of that type there may be a player's gift: left alone.) Nothing anywhere: nothing goes back (logged). dry: only count
-- what would close. Returns the ways back (backOf), and how many closed.
A.returnWaitHours = 1
function A.resolveReturns(memory, how, hours, dry)
    local list = A.returnsOf(memory)
    if #list == 0 then return {}, 0 end
    hours = tonumber(hours) or J.worldHours()
    local byN = {}
    for _, g in ipairs(A.pendingGifts(memory)) do if g.n ~= nil then byN[g.n] = g end end
    local keep, out, closed = {}, {}, 0
    for _, r in ipairs(list) do
        local g = byN[tonumber(r.n)]
        local ack, srv = A.ackOf(memory, tonumber(r.n)), r.srv
        if ack == nil and type(r.ack) == "table" then ack = r.ack end
        local late = hours - (tonumber(r.h) or hours) >= A.returnWaitHours or hours < (tonumber(r.h) or hours)
        local close, look = false, false
        if how == "dead" or (g ~= nil and g.repDone) then close = true
        elseif srv == nil then
            if g == nil then close, look = how == "dormant" or late or type(r.ack) == "table", how == "dormant" and ack ~= false end
        else
            close = how == "dormant" or ack ~= nil or g == nil
        end
        if not close then keep[#keep + 1] = r
        else
            closed = closed + 1
            if not dry then
                local done = g ~= nil and g.repDone
                local state
                if how == "dead" then state = tbl(ack) or tbl(srv)
                elseif srv ~= nil and not done then state = tbl(ack) or tbl(srv)
                elseif not done then state = tbl(r.ack) end   -- (srv nil: the server copy may still have it, unless a disarm vetted it)
                if state == nil and look and not done then
                    local saved = type(memory.shellState) == "table" and type(memory.shellState.weapons) == "table" and memory.shellState.weapons or {}
                    for i, w in ipairs(saved) do
                        if state == nil and type(w) == "table" and w.type == r.t and w.equipped ~= true and w.type ~= r.nt then
                            state = table.remove(saved, i)
                        end
                    end
                end
                local back = state ~= nil and backOf(r, state, (state == tbl(ack) or state == tbl(r.ack)) and state or nil) or nil
                if back then
                    out[#out + 1] = back
                    if how == "active" then A.noteOwn(memory, "gone", r.t) end
                elseif not done then
                    J.log(string.format("armory: the store's %s (gift #%s) came off nobody: nothing goes back", tostring(r.t), tostring(r.n)))
                end
                if r.k ~= nil then A.taken[r.k] = nil end   -- (backOf holds the item now)
                for _, p in ipairs(type(memory.jimmyGiftPending) == "table" and memory.jimmyGiftPending or {}) do
                    if type(p) == "table" and tonumber(p.n) == tonumber(r.n) then p.repDone = true end
                end
            end
        end
    end
    if not dry then memory.jimmyReturns = #keep > 0 and keep or nil end
    return out, closed
end

-- A held-up NPC disarmed (Intimidation): a gift that never reached a body goes with the others to the ground, and the
-- store weapon it would have replaced is dropped with what they carry: its return record goes. One the server's copy
-- took off (srv) is not on them: it still goes back. One only their client took off still goes back unless the disarm
-- dropped one of that type from what the server holds or knows of them (carried: those types; the server's copy, not
-- having swapped yet, dropped the old one itself): their client's word is kept on the record (r.ack), as their client
-- forgets it once the gift is gone.
function A.dropUnapplied(memory, carried)
    local dropped, keep = {}, {}
    for _, t in ipairs(type(carried) == "table" and carried or {}) do dropped[tostring(t)] = true end
    for _, r in ipairs(A.returnsOf(memory)) do
        local ack = A.ackOf(memory, tonumber(r.n))
        if type(r.srv) == "table" then keep[#keep + 1] = r
        elseif type(ack) == "table" and not dropped[r.t] then
            r.ack = copy(ack)
            keep[#keep + 1] = r
        elseif r.k ~= nil then A.taken[r.k] = nil end
    end
    memory.jimmyReturns = #keep > 0 and keep or nil
end

-- The server's side (the authority; single player too): gifts in their hands for good come off the waiting list
-- (A.settleApplied); on a multiplayer server they go into its own copy of the shell first (applyServerCopy), and store
-- weapons going back are handed back once (A.resolveReturns, then A.overflow). Scans only while numbered gifts or
-- return records may be waiting (A.maybeLive: true at start, after a A.pendGift, and once a game hour). Returns how
-- many NPCs' lists changed.
A.maybeLive, A.liveRescanHours = true, 1
function A.settleAppliedAll(hours)
    hours = tonumber(hours) or J.worldHours()
    if not A.maybeLive and hours < (tonumber(A.liveRescanAt) or 0) then return 0 end
    A.liveRescanAt = hours + A.liveRescanHours
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" or type(actors.update) ~= "function" then return 0 end
    local found = {}
    pcall(actors.each, function(r)
        if type(r.memory) == "table" and (r.memory.jimmyGiftPending ~= nil or r.memory.jimmyAmmoPending ~= nil or r.memory.jimmyReturns ~= nil) then
            found[#found + 1] = r.uid
        end
    end)
    local mp = type(isServer) == "function" and isServer() == true
    local n, waiting = 0, false
    for _, uid in ipairs(found) do
        local record = actors.read(uid)
        if mp and record and type(record.memory) == "table" and applyServerCopy(uid, record, actors) then record = actors.read(uid) end
        local memory = record and type(record.memory) == "table" and record.memory or nil
        local applied = memory and tonumber(memory.jimmyGiftApplied) or 0
        local dormant = record and record.lifecycle == "dormant"
        local how = record and (record.lifecycle == "dead" and "dead" or (dormant and "dormant" or "active")) or nil
        local due = false
        for _, g in ipairs(memory and A.pendingGifts(memory) or {}) do
            if g.n ~= nil then
                if inHand(g, applied, dormant) then due = true else waiting = true end
            end
        end
        local roundsApplied = memory and tonumber(memory.jimmyAmmoApplied) or 0
        for _, g in ipairs(memory and A.pendingRounds(memory) or {}) do
            if dormant or inHand(g, roundsApplied, dormant) then due = true else waiting = true end
        end
        local open = memory and #A.returnsOf(memory) or 0
        if open > 0 then
            -- (the gifts settled in this same update first: a gift in for good takes its record with it)
            local probe = { jimmyGiftPending = copy(memory.jimmyGiftPending), jimmyGiftApplied = memory.jimmyGiftApplied, jimmyReturns = memory.jimmyReturns,
                jimmyGiftReturned = memory.jimmyGiftReturned, shellState = memory.shellState }
            A.settleApplied(probe, dormant)
            local _, closing = A.resolveReturns(probe, how, hours, true)
            if closing > 0 then due = true end
            if closing < open then waiting = true end
        end
        local back
        if due and actors.update(uid, record.revision, function(r)
                A.settleApplied(r.memory, dormant)
                A.settleRounds(r.memory, dormant)
                back = A.resolveReturns(r.memory, how, hours)
            end) ~= nil then
            n = n + 1
            A.metrics.settledLive = A.metrics.settledLive + 1
            if back and #back > 0 then A.overflow(record, back) end
        elseif due then
            waiting = true   -- (busy: next minute)
        end
    end
    A.maybeLive = waiting
    return n
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if ModData == nil then return end
        if J.isAuthority() then
            local ok, err = pcall(A.settleAppliedAll)
            if not ok then J.log("armory: settling gifts in hand failed: " .. tostring(err)) end
        end
        if not (type(isServer) == "function" and isServer()) then
            local ok, err = pcall(A.liveTick)
            if not ok then J.log("armory: gifts into hands failed: " .. tostring(err)) end
        end
    end)
end

-- (keyed, J.keyed: the faction window words it in the player's language)
function A.summaryKeyed(siteId)
    local row = A.data().sites[siteId]
    if type(row) ~= "table" then return nil end
    row = A.of(siteId)
    local held = 0
    for _, g in ipairs(row.guns) do if g.uid then held = held + 1 end end
    return J.keyed("IGUI_ALJ_Armory_Summary", #row.guns, held, #row.melee, row.ammo)
end
function A.summary(siteId) return J.shown(A.summaryKeyed(siteId)) end

return A
