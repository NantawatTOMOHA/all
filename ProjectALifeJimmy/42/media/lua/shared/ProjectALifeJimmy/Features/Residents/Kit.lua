-- Residents' kit report (docs/schedule.md §3.5, step S12b): the weapon in a resident's hands and the rounds on them, kept
-- fresh for the faction window while they're on screen. A-Life copies an NPC's weapons and spare rounds into the record
-- only when it stores them (memory.shellState), so the server's copy is stale for as long as they stand in front of you.
--   memory.jimmyKit = { hand = <fullType>, loaded, reserve, inf, dress, wpn, h = <world hours> }
--     hand     the weapon in their hands (nil: none) - also while it is slung for a moment: A-Life moves it to its holster
--              or the back for a sip, a smoke, a bandage, and our own acts with a prop do too (K.weapon)
--     loaded   rounds in it (nil for a melee weapon)
--     reserve  A-Life's spare rounds for that weapon's slot (the shell's ProjectALifePrimaryAmmoUnits, or the Secondary
--              ones with the sidearm out: A-Life keeps them by slot, not by gun)
--     inf      A-Life's infinite-ammo flag
--     dress    how many dressings they carry (bandages and ripped sheets, clean or not): the window's Home says "bleeding and
--              has no bandage" only when this says 0
--     wpn      every weapon on the body (K.weapons: { { t, slot, eq } }, at most K.maxWeapons): the People sheet's "Also
--              carries" from what they really have, not from A-Life's last save (stale while they stand there)
-- Written on the machine running the NPC's AI (J.aiUids: the owning client in multiplayer, the game in single player),
-- only for residents, when any of it changes - at most once every K.writeMs for one NPC - and again every K.beatHours
-- while nothing changes, so the report's age says the writer is alive. A-Life's transient update, as jimmyIntent's
-- (Intent.lua): the client's next report carries it to the server, which keeps it because jimmyKit is one of
-- Relay.clientKeys. The server reads it in FactionPage.lua (P.kit), and falls back to memory.shellState for someone off
-- screen. Nothing on the NPC's machine reads it, so it isn't in Relay.keys. Numbers: docs/tuning.md ("Daily life (Phase 6:
-- the schedule)").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local K = R.kit or {}
R.kit = K
K.writeMs = 30000     -- one NPC's report is written at most this often (real time)
K.beatHours = 0.5     -- ... and again after this long (game hours) with nothing changed
K.checkMs = 1000      -- how often the bodies are read
K.written, K.writtenAt, K.writtenH = {}, {}, {}
K.metrics = K.metrics or { written = 0 }

-- Our fields straight, or from the old MP relay copy (J.relayCopy) on a record not cleaned yet.
local function field(memory, key)
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

-- The mod data key of the spare rounds that go with the weapon in a body's hands (Core's J.reserveKey: by A-Life's slot).
function K.reserveKey(data, item) return J.reserveKey(data, item) end

-- The weapon a body has out: the one in its hands; with the hands empty, or busy with something that is no weapon,
-- A-Life's active weapon (Weapons.current: the inventory item marked ProjectALifeActiveWeapon, the one its saved state
-- calls equipped). A-Life slings the weapon and empties the primary hand for every hands-free pose (eating, drinking,
-- smoking, sitting, tending: ALifeAnimations presentWeapon), puts the bandage in that hand to dress a wound, and our own
-- prop acts (Services/Acts.lua A.busyHands) do the same: read from the hand alone, each of those was "empty hands, no
-- rounds" (or a bandage as the weapon) for the seconds it lasted, and a change to write twice over.
function K.weapon(shell)
    local _, item = J.call(shell, "getPrimaryHandItem")
    local _, weapon = J.call(item, "IsWeapon")
    if item ~= nil and weapon == true then return item end
    local weapons = ProjectALife and ProjectALife.Weapons
    if weapons and type(weapons.current) == "function" then
        local ok, active = pcall(weapons.current, shell)
        if ok and active ~= nil then return active end
    end
    return nil
end

-- What's on a body now: { hand, loaded, reserve, inf }.
function K.read(shell)
    if shell == nil then return nil end
    local item = K.weapon(shell)
    local _, fullType = J.call(item, "getFullType")
    local hand = type(fullType) == "string" and fullType ~= "" and fullType ~= "Base.BareHands" and fullType or nil   -- (A-Life's unarmed fallback)
    local okData, data = J.call(shell, "getModData")
    data = okData and type(data) == "table" and data or {}
    local magazines = ProjectALife and ProjectALife.MagazineState
    local loaded
    local _, ranged = J.call(item, "isRanged")
    if hand ~= nil and ranged == true then
        if magazines and type(magazines.current) == "function" then
            local ok, n = pcall(magazines.current, item)
            loaded = ok and tonumber(n) or nil
        end
        if loaded == nil then
            local _, n = J.call(item, "getCurrentAmmoCount")
            loaded = tonumber(n) or 0
        end
        loaded = math.max(0, math.floor(loaded))
    end
    local reserve = tonumber(data[K.reserveKey(data, item)]) or 0
    local inf = false
    if magazines and type(magazines.isInfinite) == "function" then
        local ok, yes = pcall(magazines.isInfinite, shell)
        inf = ok and yes == true
    else
        inf = data.ProjectALifeInfiniteAmmo == true or tostring(data.ProjectALifeInfiniteAmmo) == "true"
    end
    return { hand = hand, loaded = loaded, reserve = math.max(0, math.floor(reserve)), inf = inf or nil, dress = K.dressings(shell),
        wpn = K.weapons(shell, item) }
end

-- The weapons in a body's inventory, in its order: { { t, slot (A-Life's), eq (the one out: K.weapon) } }, never A-Life's
-- bare hands; nil when the inventory can't be read.
K.maxWeapons = 8
function K.weapons(shell, out)
    local _, inventory = J.call(shell, "getInventory")
    local okI, items = J.call(inventory, "getItems")
    local _, size = J.call(okI and items or nil, "size")
    if tonumber(size) == nil then return nil end
    local weapons = ProjectALife and ProjectALife.Weapons
    local list = {}
    for i = 0, tonumber(size) - 1 do
        if #list >= K.maxWeapons then break end
        local item = items:get(i)
        local _, weapon = J.call(item, "IsWeapon")
        local _, t = J.call(item, "getFullType")
        if weapon == true and type(t) == "string" and t ~= "" and t ~= "Base.BareHands" then
            local slot
            if weapons and type(weapons.slot) == "function" then
                local ok, s = pcall(weapons.slot, item)
                slot = ok and type(s) == "string" and s or nil
            end
            list[#list + 1] = { t = t, slot = slot, eq = (out ~= nil and item == out) or nil }
        end
    end
    return list
end

local function sameWeapons(a, b)
    if a == nil or b == nil then return a == b end
    if #a ~= #b then return false end
    for i, w in ipairs(a) do
        local v = b[i]
        if type(v) ~= "table" or v.t ~= w.t or v.slot ~= w.slot or (v.eq == true) ~= (w.eq == true) then return false end
    end
    return true
end

-- Dressings in a body's inventory (the ones A-Life and our self-care bandage with), or nil when it can't be read.
K.dressingTypes = { "Base.Bandage", "Base.AlcoholBandage", "Base.RippedSheets", "Base.AlcoholRippedSheets" }
function K.dressings(shell)
    local okInv, inventory = J.call(shell, "getInventory")
    if not okInv or inventory == nil then return nil end
    local n = 0
    for _, t in ipairs(K.dressingTypes) do
        local ok, count = J.call(inventory, "getCountTypeRecurse", t)
        if not ok or tonumber(count) == nil then return nil end   -- (unread is unknown, never "none")
        n = n + tonumber(count)
    end
    return n
end

function K.same(a, b)
    if a == nil or b == nil then return a == b end
    return a.hand == b.hand and a.loaded == b.loaded and a.reserve == b.reserve and (a.inf == true) == (b.inf == true) and a.dress == b.dress
        and sameWeapons(a.wpn, b.wpn)
end

-- Store it in the record: on a change (not within K.writeMs of the last write) or once K.beatHours have gone by. The
-- first report for someone this machine has just begun to run goes at once.
function K.write(uid, record, kit, now, hours)
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if registry == nil or type(registry.updateTransient) ~= "function" then return false end
    hours = tonumber(hours) or J.worldHours()
    local last = K.written[uid]
    if last ~= nil then
        local beat = hours - (K.writtenH[uid] or -math.huge) >= K.beatHours
        if K.same(last, kit) and not beat then return false end
        if now - (K.writtenAt[uid] or -math.huge) < K.writeMs then return false end
    end
    local value = { hand = kit.hand, loaded = kit.loaded, reserve = kit.reserve, inf = kit.inf, dress = kit.dress, wpn = kit.wpn, h = hours }
    local ok = registry.updateTransient(uid, record.revision, function(r)
        r.memory = r.memory or {}
        r.memory.jimmyKit = value
    end, true)   -- (noResult: no copy of the record handed back)
    if ok == nil then return false end   -- (A-Life's revision check turned it away: tried again at the next read)
    K.written[uid], K.writtenAt[uid], K.writtenH[uid] = kit, now, hours
    K.metrics.written = K.metrics.written + 1
    return true
end

-- Every resident this machine runs. Returns how many reports were written.
function K.sync(now)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" then return 0 end
    local live, n = {}, 0
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        -- (peek: the record itself, only read here - A-Life's read copies the whole record, once a second for everyone)
        local record
        if type(actors.peek) == "function" then record = actors.peek(uid) else record = actors.read(uid) end
        local memory = record ~= nil and type(record.memory) == "table" and record.memory or nil
        if memory ~= nil and record.lifecycle == "active" and type(field(memory, "jimmyResident")) == "table" then
            local kit = K.read(J.shellOf(uid))
            if kit ~= nil and K.write(uid, record, kit, now) then n = n + 1 end
        end
    end
    -- someone this machine no longer runs: their next report here goes at once
    for uid in pairs(K.written) do
        if not live[uid] then K.written[uid], K.writtenAt[uid], K.writtenH[uid] = nil, nil, nil end
    end
    return n
end

K.nextMs = 0
function K.onTick()
    local now = J.nowMs()
    if now < K.nextMs then return end
    K.nextMs = now + K.checkMs
    if not J.enabled("residents") then return end
    local ok, err = pcall(K.sync, now)
    if not ok then J.log("residents kit report failed: " .. tostring(err)) end
end

if Events ~= nil and Events.OnTick and not K.hooked then
    K.hooked = true
    Events.OnTick.Add(function() K.onTick() end)
end

return K
