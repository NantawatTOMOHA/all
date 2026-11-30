-- Injuries with A-Life's own wounds running (J.alifeWoundsOn): our wound core stays off and A-Life's injury list
-- (Health's ProjectALifeInjuries / memory.injuries, entries { p, k, s, h, b, sp }) is the only record of a wound. On top of
-- it, a thin layer of ours (memory.jimmyWoundExtra, keyed by W.key of an A-Life entry):
--   lodged       a bullet wound kept its bullet (rolled once when A-Life records the wound): it doesn't heal until removed
--   disinfected  no wound infection of ours can start; one already there is cleared
--   infected     (open wounds not disinfected, rolled every ten minutes on the server): heals four times slower
--   stitched     a deep wound: closed the way A-Life closes one (its b flag, on the body it binds) and heals faster
-- The heal times change only through A-Life's own Wounds.healedAt (a pure query its prune asks while Health.injuryTick
-- runs), so its tick, bleeding, regeneration and limp stay its own. Bandage and Splint are A-Life's own treatment
-- (its "npcWounds" command); Disinfect, Stitch and Remove Bullet are ours (Server14.lua "npcTreat14").
-- Medical Check (MedicalWindow.lua) shows this list; A-Life's own wound entries are hidden wherever ours is offered.
-- With A-Life's wounds off (Combat_Wounds) none of this runs (W.on is false): our own wound core does instead.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
local J = ProjectALifeJimmy
local Inj = J.Injuries

local W = J.Wounds14 or {}
J.Wounds14 = W
Inj.w14 = W

W.stitchSpeed = 1.5      -- a stitched wound heals this much faster (1.3: stitched factor 1.5)
W.infectedSlow = 4       -- an infected wound takes this many times as long (1.3: a quarter of the speed)
W.openKinds = { scratch = true, laceration = true, deep = true, bite = true, bullet = true, burn = true }

-- The 1.4 layer runs: our feature on, A-Life 1.4 with its own wounds running.
function W.on() return J.enabled("injuries") and J.alifeWoundsOn() end

-- An A-Life entry's key: part, kind and the hour it was made or last deepened (Wounds.add moves h when a hit deepens it,
-- so a deepened wound is a new one to us). Three decimals: the same on every machine after the trip through a command.
function W.key(injury)
    if type(injury) ~= "table" then return nil end
    return string.format("%s|%s|%.3f", tostring(injury.p), tostring(injury.k), tonumber(injury.h) or 0)
end

-- Our extras for a memory (straight, or the old relay copy): { w = { [key] = flags }, lastHours }.
function W.extras(memory)
    local extra = Inj.field(memory, "jimmyWoundExtra")
    return type(extra) == "table" and type(extra.w) == "table" and extra or nil
end
function W.flagsFor(memory, key)
    local extra = W.extras(memory)
    return extra and key and extra.w[key] or nil
end

-- A-Life's heal hour with our flags: a lodged bullet never heals, infected ones take longer, stitched ones less.
function W.adjustedAt(injury, flags, at)
    if type(flags) ~= "table" or tonumber(at) == nil then return at end
    if flags.lodged then return math.huge end
    local h = tonumber(injury.h) or 0
    local factor = 1
    if flags.stitched then factor = factor / W.stitchSpeed end
    if flags.infected then factor = factor * W.infectedSlow end
    return h + (at - h) * factor
end

-- The NPC whose injuries A-Life's tick is pruning (set by the Health.injuryTick wrap), and its flags, read once a tick.
W.tick = { uid = nil, read = false, extra = nil }
local function tickExtra()
    local t = W.tick
    if t.uid == nil then return nil end
    if not t.read then
        t.read = true
        local reg = ProjectALife and ProjectALife.ActorRegistry
        local record
        if type(reg) == "table" then
            if type(reg.peek) == "function" then record = reg.peek(t.uid) elseif type(reg.read) == "function" then record = reg.read(t.uid) end
        end
        t.extra = W.extras(type(record) == "table" and record.memory or nil)
    end
    return t.extra
end

function W.injuryTickWrap(original)
    return function(shell, data, now, ...)
        W.tick.uid, W.tick.read, W.tick.extra = nil, false, nil   -- (a tick that raised inside A-Life's pcall left one set)
        -- (not only when the list is on the body already: a body that just loaded gets it from memory.injuries inside this
        -- tick, which then prunes all the time it spent off screen, so our flags must count on that first tick too)
        local uid = W.on() and type(data) == "table" and data.ProjectALifeUID or nil
        if type(uid) ~= "string" then return original(shell, data, now, ...) end
        W.tick.uid, W.tick.read, W.tick.extra = uid, false, nil
        local a, b = original(shell, data, now, ...)
        W.tick.uid, W.tick.read, W.tick.extra = nil, false, nil
        return a, b
    end
end

function W.healedAtWrap(original)
    return function(injury, ...)
        local at = original(injury, ...)
        if W.tick.uid == nil or not W.on() then return at end
        local extra = tickExtra()
        local flags = extra and extra.w[W.key(injury)] or nil
        if flags == nil then return at end
        return W.adjustedAt(injury, flags, at)
    end
end

-- A bullet wound A-Life just recorded: the server rolls whether the bullet stayed in (once per wound). A hit that
-- deepened a wound we had flags for moves them to its new key (`from`).
local function send(command, args)
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, command, args) end
    elseif J.commands[command] then
        J.commands[command](nil, args)
    end
end
W.send = send

function W.addInjuryWrap(original)
    return function(target, data, cause, zone, ...)
        local before
        -- On a dedicated server addInjury first reloads the body's list from the record (Health.refreshInjuries), so
        -- the list on the body can be stale: reload it the same way before taking the snapshot.
        local health = ProjectALife and ProjectALife.Health
        if W.on() and type(data) == "table" and type(health) == "table" and type(health.refreshInjuries) == "function" then
            pcall(health.refreshInjuries, data)
        end
        if W.on() and type(data) == "table" and type(data.ProjectALifeInjuries) == "table" then
            before = {}
            for _, i in ipairs(data.ProjectALifeInjuries) do
                if type(i) == "table" and i.b ~= true then before[tostring(i.p) .. "|" .. tostring(i.k)] = W.key(i) end
            end
        end
        local part, kind, severity = original(target, data, cause, zone, ...)
        if W.on() and type(data) == "table" and type(data.ProjectALifeUID) == "string" and type(data.ProjectALifeInjuries) == "table" then
            pcall(W.noteInjury, data, part, kind, before)
        end
        return part, kind, severity
    end
end

function W.noteInjury(data, part, kind, before)
    if part == nil or kind == nil then return false end
    for _, i in ipairs(data.ProjectALifeInjuries) do
        if type(i) == "table" and i.p == part and i.k == kind and i.b ~= true then
            local key = W.key(i)
            local from = before and before[tostring(part) .. "|" .. tostring(kind)] or nil
            if from == key then from = nil end
            if kind == "bullet" or from ~= nil then
                send("npcWound14", { uid = data.ProjectALifeUID, key = key, kind = kind, from = from })
                return true
            end
            return false
        end
    end
    return false
end

-- ---------------------------------------------------------------- treatments on 1.4
-- route "alife": A-Life's own treatment (its npcWounds command, its kits). route "ours": Server14.lua.
-- blocked(i): a text key when A-Life has nothing that matches (the entry shows greyed with it).
local function bleeds(i)
    local kinds = ProjectALife and ProjectALife.Wounds and ProjectALife.Wounds.kinds
    local k = (type(kinds) == "table" and kinds or Inj.kinds)[i.kind]
    return k ~= nil and k.bleed ~= nil
end
W.treatments = {
    removeBullet = { route = "ours", needs = function(i) return i.lodged == true end, kits = Inj.treatments.removeBullet.kits,
        keep = Inj.treatments.removeBullet.keep, missing = "IGUI_ALJ_Treat_RemoveBullet_Missing" },
    disinfect = { route = "ours", needs = function(i) return W.openKinds[i.kind] == true and not i.disinfected end,
        kits = Inj.treatments.disinfect.kits, missing = "IGUI_ALJ_Treat_Disinfect_Missing" },
    bandage = { route = "alife", needs = function(i) return (bleeds(i) or i.kind == "burn") and not i.bandaged and not i.stitched end,
        blocked = function(i) if not bleeds(i) then return "IGUI_ALJ_Medical_NoBurnDressing" end return nil end,
        kits = { { "Base.AlcoholBandage" }, { "Base.Bandage" }, { "Base.AlcoholRippedSheets" }, { "Base.RippedSheets" } },
        missing = "IGUI_ALJ_Treat_Bandage_Missing" },
    stitch = { route = "ours", needs = function(i) return i.kind == "deep" and not i.stitched end,
        kits = Inj.treatments.stitch.kits, keep = Inj.treatments.stitch.keep, missing = "IGUI_ALJ_Treat_Stitch_Missing" },
    splint = { route = "alife", needs = function(i) return i.kind == "fracture" and not i.splinted end,
        kits = { { "Base.Splint" } }, missing = "IGUI_ALJ_Treat_Splint_Missing14" },
}
-- What ours writes on a wound's flags.
W.sets = { removeBullet = { lodged = false }, disinfect = { disinfected = true, infected = false }, stitch = { stitched = true } }

function W.kitIn(inventory, treatment)
    local t = W.treatments[treatment]
    for _, kit in ipairs(t and t.kits or {}) do
        local all = true
        for _, itemType in ipairs(kit) do
            local _, item = J.call(inventory, "getFirstTypeRecurse", itemType)
            if item == nil then all = false break end
        end
        if all then return kit end
    end
    return nil
end

function W.treatMissing(id)
    local t = W.treatments[id]
    return t and t.missing and J.t(t.missing) or nil
end

-- ---------------------------------------------------------------- the window's view of A-Life's list
-- A-Life's list (from its npcWounds reply) as the window's wounds: { id = key, part, kind, severity, atHours, bandaged,
-- splinted, stitched, disinfected, infected, lodged, progress, bleeding, alife = true, raw }.
function W.view(list, hours, memory)
    local out = { injuries = {}, raw = {}, alife = true }
    local Wd = ProjectALife and ProjectALife.Wounds
    hours = tonumber(hours) or J.worldHours()
    for _, raw in ipairs(type(list) == "table" and list or {}) do
        if type(raw) == "table" then
            local key = W.key(raw)
            local flags = W.flagsFor(memory, key) or {}
            local bleeding = false
            if Wd and type(Wd.bleeding) == "function" then
                local ok, b = pcall(Wd.bleeding, raw, hours)
                bleeding = ok and b == true
            end
            local progress = 0
            local healedAt = J.wrapped["injuries:ProjectALife.Wounds.healedAt"] or (Wd and Wd.healedAt)
            if type(healedAt) == "function" then
                local ok, at = pcall(healedAt, raw)
                at = ok and W.adjustedAt(raw, flags, tonumber(at)) or nil
                local h = tonumber(raw.h) or 0
                if at ~= nil and at ~= math.huge and at > h then progress = math.max(0, math.min(1, (hours - h) / (at - h))) end
            end
            out.raw[#out.raw + 1] = raw
            out.injuries[#out.injuries + 1] = { id = key, part = raw.p, kind = raw.k, severity = tonumber(raw.s) or 0, atHours = tonumber(raw.h) or 0,
                bandaged = raw.b == true and not flags.stitched, splinted = raw.sp == true, stitched = flags.stitched == true,
                disinfected = flags.disinfected == true, infected = flags.infected == true, lodged = flags.lodged == true,
                progress = progress, bleeding = bleeding, alife = true }
        end
    end
    return out
end

-- A-Life's limp from its own list (Wounds.effects), for the window's moodles.
function W.limps(view, hours)
    local Wd = ProjectALife and ProjectALife.Wounds
    if type(view) ~= "table" or not (Wd and type(Wd.effects) == "function") then return false end
    local ok, limp = pcall(Wd.effects, view.raw, tonumber(hours) or J.worldHours())
    return ok and limp == true
end

-- ---------------------------------------------------------------- the list on the machine running the NPC
-- On an MP client that runs the NPC (A-Life's Executor), the body's own list (modData ProjectALifeInjuries) is the newest
-- one: hits, the heal tick and medics change it there. A-Life's npcWounds view on the server answers from the stored copy
-- (memory.injuries, reloaded by Health.refreshInjuries), which only catches up when this machine writes the list into the
-- record (Health.persistInjuries, on a change of the list) and its next report carries it. That copy can lag for minutes:
-- a downed NPC showed no wounds until a medic's dressing wrote the list again. Returns the list (and the body's modData
-- when the list is on the body), or nil where this machine doesn't run them (the server's answer is all there is).
function W.ownList(uid, shell)
    if not J.isMultiplayerClient() or type(uid) ~= "string" then return nil end
    local ex = ProjectALife and ProjectALife.Executor
    if type(ex) ~= "table" or type(ex.executesUid) ~= "function" then return nil end
    local ok, runs = pcall(ex.executesUid, uid)
    if not ok or runs ~= true then return nil end
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" or data.ProjectALifeUID ~= uid then return nil end
    if type(data.ProjectALifeInjuries) == "table" then return data.ProjectALifeInjuries, data end
    -- (not on the body: never loaded yet, or all healed, when A-Life drops it; either way the record's copy is the list)
    local reg = ProjectALife.ActorRegistry
    local record = type(reg) == "table" and type(reg.peek) == "function" and reg.peek(uid) or nil
    local stored = type(record) == "table" and type(record.memory) == "table" and record.memory.injuries or nil
    return type(stored) == "table" and stored or {}, nil
end

-- A list's entries with their dressing and splint, in one string (to tell whether two copies differ).
function W.signature(list)
    local parts = {}
    for _, i in ipairs(type(list) == "table" and list or {}) do
        if type(i) == "table" then
            parts[#parts + 1] = string.format("%s|%s|%s|%s", tostring(W.key(i)), tostring(tonumber(i.s) or 0),
                i.b == true and "b" or "", i.sp == true and "sp" or "")
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- The record's copy brought level with the body, the way A-Life writes it after every change of the list, so the next
-- report takes it to the server and A-Life's Bandage / Splint there (and our Stitch, Disinfect, Remove Bullet) find the
-- wounds the window shows. Only when the copies differ.
function W.syncStored(uid, data)
    if type(uid) ~= "string" or type(data) ~= "table" or type(data.ProjectALifeInjuries) ~= "table" then return false end
    local health = ProjectALife and ProjectALife.Health
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if type(health) ~= "table" or type(health.persistInjuries) ~= "function" or type(reg) ~= "table" or type(reg.peek) ~= "function" then return false end
    local record = reg.peek(uid)
    if type(record) ~= "table" then return false end
    local stored = type(record.memory) == "table" and record.memory.injuries or nil
    if W.signature(stored) == W.signature(data.ProjectALifeInjuries) then return false end
    local ok, written = pcall(health.persistInjuries, data)
    if ok and written == true then W.client.resynced = (W.client.resynced or 0) + 1 end
    return ok and written == true
end

-- ---------------------------------------------------------------- A-Life's own treat entries, hidden next to ours
-- A-Life's wound entries (its WoundsMenu.addOptions): for anyone our Medical Check is offered for (the same check its
-- menu uses, Treat's allowed), they're taken off the menu again, so there's one treat menu (ours); for anyone else they stay.
W.alifeEntries = { "Check wounds", "Dress their wounds", "Splint their fracture" }

function W.hideFor(playerNum, worldobjects)
    local menu = ProjectALife and ProjectALife.WoundsMenu
    local MW = Inj.medical
    if not W.on() or type(menu) ~= "table" or type(menu.patientNear) ~= "function" or type(menu.clickedSquare) ~= "function" or MW == nil then return nil end
    local square = menu.clickedSquare(worldobjects)
    local _, uid = menu.patientNear(square)
    if type(uid) ~= "string" then return nil end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum) or nil
    for _, patient in ipairs(MW.npcsNear(square)) do
        if patient.uid == uid and (player == nil or Inj.treat.allowed(patient.record, player)) then return uid end
    end
    return nil
end

function W.addOptionsWrap(original)
    return function(playerNum, context, worldobjects, ...)
        local result = original(playerNum, context, worldobjects, ...)
        local ok, uid = pcall(W.hideFor, playerNum, worldobjects)
        if ok and uid ~= nil and type(context) == "table" and type(context.removeOptionByName) == "function" then
            local Text = ProjectALife.Text
            for _, english in ipairs(W.alifeEntries) do
                local name = (type(Text) == "table" and type(Text.ui) == "function") and Text.ui(english) or english
                pcall(context.removeOptionByName, context, name)
            end
        end
        return result
    end
end

-- ---------------------------------------------------------------- A-Life's wound replies for our window
-- The window asks A-Life (npcWounds, view / treat / splint); its reply comes back through Health.reply in single
-- player (to the function it kept at load) and WoundsMenu.receive on an MP client. A reply for the patient our window
-- asked about, while we're waiting for one, is ours (A-Life would say it over the player's head); anything else goes on.
W.client = { asked = {}, staleMs = 3000, take = nil, resynced = 0 }
function W.ask(player, args)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return false end
    local list = W.client.asked[args.uid] or {}
    W.client.asked[args.uid] = list
    list[#list + 1] = J.nowMs()
    if J.isMultiplayerClient() then
        if type(sendClientCommand) == "function" then sendClientCommand(player, "ProjectALife", "npcWounds", args) return true end
        return false
    end
    local health = ProjectALife and ProjectALife.Health
    if type(health) == "table" and type(health.onClientCommand) == "function" then
        health.onClientCommand("ProjectALife", "npcWounds", player, args)
        return true
    end
    return false
end

function W.claim(payload)
    if type(payload) ~= "table" or type(payload.uid) ~= "string" then return false end
    local list = W.client.asked[payload.uid]
    if list == nil then return false end
    local now = J.nowMs()
    while #list > 0 and now - list[1] > W.client.staleMs do table.remove(list, 1) end
    if #list == 0 then W.client.asked[payload.uid] = nil return false end
    table.remove(list, 1)
    if #list == 0 then W.client.asked[payload.uid] = nil end
    if type(W.client.take) == "function" then pcall(W.client.take, payload) end
    local panel = ProjectALife and ProjectALife.WoundPanel
    local open = type(panel) == "table" and type(panel.instance) == "table" and panel.instance.uid == payload.uid
    return not open   -- (A-Life's own panel open on them too: it gets the reply as well)
end

function W.replyWrap(original)
    return function(player, payload, ...)
        if not (type(isServer) == "function" and isServer()) and W.on() and W.claim(payload) then return true end
        return original(player, payload, ...)
    end
end

function W.receiveWrap(original)
    return function(payload, ...)
        if W.on() and W.claim(payload) then return nil end
        return original(payload, ...)
    end
end

-- Hooks (Injuries' install).
function W.install(clientSide)
    J.wrap("injuries", "ProjectALife.Health", "addInjury", W.addInjuryWrap)
    J.wrap("injuries", "ProjectALife.Health", "injuryTick", W.injuryTickWrap)
    J.wrap("injuries", "ProjectALife.Health", "reply", W.replyWrap)
    J.wrap("injuries", "ProjectALife.Wounds", "healedAt", W.healedAtWrap)
    if clientSide then
        J.wrap("injuries", "ProjectALife.WoundsMenu", "addOptions", W.addOptionsWrap)
        J.wrap("injuries", "ProjectALife.WoundsMenu", "receive", W.receiveWrap)
    end
end

return W
