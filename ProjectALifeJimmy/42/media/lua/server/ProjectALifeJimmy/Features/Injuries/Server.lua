-- Injuries (server): the record of every NPC's wounds, and healing over time.
--   "npcInjured" { uid, part, kind, severity }: queued, then written into memory.jimmyBody on
--     the next tick. The same NPC reported twice within dedupeMs (the attacker's machine and
--     the NPC's) counts once. The same wound kind on the same part deepens the old one (not a
--     bandaged or stitched one: the new hit is a wound of its own). Each wound keeps its source (zombie, firearm...).
--   "npcTreated" { uid, what = "bandage" }: one wound gets bandaged, the worst bleeding one.
--   Healing (every ten game minutes, loaded or not): each wound heals over its kind's time,
--     scaled by severity and Injuries_HealSpeed; not while it's still bleeding, a fracture
--     without a splint at a quarter of the speed, stitched wounds half as fast again. Healed wounds go.
--   Bullet wounds keep the bullet half the time (lodged): no healing until it's removed.
--   Open wounds that aren't disinfected can get infected (4 percent a game hour, 1 bandaged):
--     infected wounds heal at a quarter of the speed and hurt more, until disinfected.
--   Off-screen resident medics (conduct "medic") see to one wound per ten minutes at their base.
--   "npcTreat" { uid, injuryId, treatment }: a player bandages, stitches or splints a wound
--     (Treat.lua). Checked here: close, not hostile (or surrendered to them), the wound needs it,
--     and the player has the kit, which is used up here. Doctor XP, and a small standing deed
--     with their faction and crew (not your own people).
--   A-Life 1.4 with its own wounds running (Inj.core; not with its Combat_Wounds off): nothing is recorded, healed or treated here, and every
--   memory.jimmyBody is cleared once (S.clearBodies), so no stale wound of ours shows or counts anywhere.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
local J = ProjectALifeJimmy
local Inj = J.Injuries

local S = { nearTiles = 60, treatTiles = 5, dedupeMs = 400, treatPoints = 3, lodgeChance = 50, infectPerHour = 0.04, infectBandaged = 0.01, pending = {}, lastReport = {}, metrics = { wounds = 0, healed = 0, bandaged = 0 } }
Inj.server = S

local function enabled() return Inj.core() end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function near(player, record, tiles)
    if player == nil or not J.isMultiplayer() then return true end
    tiles = tiles or S.nearTiles
    local x, y = J.xy(record.worldPosition)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    return x ~= nil and tonumber(px) ~= nil and (x - px) ^ 2 + (y - py) ^ 2 <= tiles * tiles
end

-- A reported wound (or treatment): believable? Queue it.
function S.report(player, args, now)
    if not enabled() or type(args) ~= "table" or type(args.uid) ~= "string" then return nil, "off" end
    local reg = actors()
    local record = reg and reg.read(args.uid)
    if record == nil or record.lifecycle == "dead" then return nil, "no_npc" end
    if not near(player, record) then return nil, "too_far" end
    if args.what ~= nil then
        S.pending[#S.pending + 1] = { uid = args.uid, what = tostring(args.what) }
        return true
    end
    if Inj.kinds[args.kind] == nil or Inj.parts[args.part] == nil then return nil, "bad_wound" end
    now = now or J.nowMs()
    local hazard = args.cause == "fall" or args.cause == "fire"   -- several at once (both legs), not a double-reported hit
    if not hazard and now - (S.lastReport[args.uid] or -math.huge) < S.dedupeMs then return nil, "duplicate" end
    if not hazard then S.lastReport[args.uid] = now end
    S.pending[#S.pending + 1] = { uid = args.uid, part = args.part, kind = args.kind,
        severity = math.max(1, math.min(100, math.floor(tonumber(args.severity) or 30))),
        source = S.sources[args.cause] and args.cause or nil }
    return true
end

-- Rolls (tests replace them).
function S.lodgeRoll() local ok, v = pcall(ZombRand, 100) return (ok and tonumber(v) or math.random(0, 99)) + 1 end
function S.infectRoll()
    local ok, v = pcall(ZombRandFloat, 0, 1)
    return ok and tonumber(v) or math.random()
end

-- What caused a wound (kept on it, for the log when someone bleeds out).
S.sources = { zombie = true, firearm = true, blade = true, blunt = true, fists = true, vehicle = true, fall = true, fire = true }

local function deepen(i, wound, hours)
    i.severity = math.min(100, math.max(i.severity, wound.severity) + math.floor(math.min(i.severity, wound.severity) / 2))
    i.atHours, i.progress = hours, 0
    i.source = wound.source or i.source
    return i
end

-- Add one wound to a body (in place). The same kind on the same part deepens that wound, unless it's bandaged or
-- stitched: a new hit there is a wound of its own (it used to take the dressing off the old one and restart its
-- clotting; a stitched deep wound took the new one in and never bled). With the body at the wound cap, a new wound
-- that would be the first to go (the least severe) opens the covered one instead, as before.
function S.addWound(body, wound, hours)
    local covered
    for _, i in ipairs(body.injuries) do
        if i.part == wound.part and i.kind == wound.kind then
            if not i.bandaged and not i.stitched then return deepen(i, wound, hours) end
            covered = covered or i
        end
    end
    if covered ~= nil and #body.injuries >= Inj.maxInjuries then
        local least = true
        for _, i in ipairs(body.injuries) do if (tonumber(i.severity) or 0) <= wound.severity then least = false end end
        if least then
            covered.bandaged, covered.stitched = false, false
            return deepen(covered, wound, hours)
        end
    end
    local injury = { id = body.nextId or 1, part = wound.part, kind = wound.kind, severity = wound.severity,
        atHours = hours, bandaged = false, progress = 0, source = wound.source }
    if wound.kind == "bullet" and S.lodgeRoll() <= S.lodgeChance then injury.lodged = true end
    body.nextId = injury.id + 1
    body.injuries[#body.injuries + 1] = injury
    if #body.injuries > Inj.maxInjuries then
        local least = 1
        for n, i in ipairs(body.injuries) do if i.severity < body.injuries[least].severity then least = n end end
        table.remove(body.injuries, least)
    end
    return injury
end

-- Treat a body (in place): "bandage" covers one wound, the worst one still bleeding (else the
-- worst that could). One dressing, one wound.
function S.treat(body, what, hours)
    if what ~= "bandage" then return 0 end
    hours = hours or J.worldHours()
    local best, bestScore
    for _, i in ipairs(body.injuries) do
        if Inj.treatments.bandage.needs(i) then
            local score = (Inj.bleeding(i, hours) and 1000 or 0) + (tonumber(i.severity) or 0)
            if bestScore == nil or score > bestScore then best, bestScore = i, score end
        end
    end
    if best == nil then return 0 end
    best.bandaged = true
    return 1
end

-- Write the queued reports.
function S.flush(hours)
    local reg = actors()
    if reg == nil or #S.pending == 0 then return 0 end
    hours = hours or J.worldHours()
    local queue = S.pending
    S.pending = {}
    local done = 0
    for _, item in ipairs(queue) do
        local record = reg.read(item.uid)
        -- (a new wound on an A-Life 1.5 companion is A-Life's to heal: J.alifeCompanion; a player's treatment still lands)
        local companion = record ~= nil and J.alifeCompanion(record.memory) and item.set == nil and item.what == nil
        if record ~= nil and record.lifecycle ~= "dead" and not companion then
            reg.update(item.uid, record.revision, function(x)
                x.memory = type(x.memory) == "table" and x.memory or {}
                local body = type(x.memory.jimmyBody) == "table" and x.memory.jimmyBody or { injuries = {}, nextId = 1 }
                body.injuries = type(body.injuries) == "table" and body.injuries or {}
                body.lastHours = body.lastHours or hours
                if item.set then
                    for _, i in ipairs(body.injuries) do
                        if i.id == item.set.id then for k, v in pairs(item.set.sets or {}) do i[k] = v end end
                    end
                elseif item.what then
                    S.metrics.bandaged = S.metrics.bandaged + S.treat(body, item.what, hours)
                else
                    S.addWound(body, item, hours)
                    S.metrics.wounds = S.metrics.wounds + 1
                end
                x.memory.jimmyBody = #body.injuries > 0 and body or nil
            end)
            if item.kind then J.emit("npcWounded", { uid = item.uid, severity = item.severity, kind = item.kind }) end
            done = done + 1
        end
    end
    return done
end

-- Heal a body (in place) up to game hour hours; returns how many wounds healed.
function S.heal(body, hours, pace)
    local dt = math.max(0, hours - (tonumber(body.lastHours) or hours))
    body.lastHours = hours
    if dt <= 0 then return 0 end
    local speed = math.max(0.1, (tonumber(J.opt("Injuries_HealSpeed", 100)) or 100) / 100) * (tonumber(pace) or 1)
    local healed, kept = 0, {}
    for _, i in ipairs(body.injuries) do
        local kind = Inj.kinds[i.kind]
        local factor = 1
        if kind == nil or i.lodged then factor = 0
        elseif Inj.bleeding(i, hours) then factor = 0
        elseif i.kind == "fracture" and not i.splinted then factor = 0.25
        elseif i.stitched then factor = 1.5 end
        if i.infected then factor = factor * 0.25 end
        if Inj.openKinds[i.kind] and not i.disinfected and not i.infected and J.opt("Injuries_WoundInfection", true) == true then
            local perHour = i.bandaged and S.infectBandaged or S.infectPerHour
            if S.infectRoll() < 1 - (1 - perHour) ^ dt then i.infected = true end
        end
        local healHours = (kind and kind.heal or 72) * (0.5 + (tonumber(i.severity) or 50) / 100)
        i.progress = math.min(1, (tonumber(i.progress) or 0) + dt / healHours * speed * factor)
        if i.progress >= 1 then healed = healed + 1 else kept[#kept + 1] = i end
    end
    body.injuries = kept
    return healed
end

-- An off-screen medic at a base sees to one wound: a bleeding one is bandaged, else a break
-- splinted. (On screen, A-Life's own medic conduct does it, with a bandage from their kit.)
function S.medicTreats(body)
    for _, want in ipairs({ "bandage", "splint" }) do
        local t = Inj.treatments[want]
        for _, i in ipairs(body.injuries) do
            if t.needs(i) then
                i[t.field] = true
                return want
            end
        end
    end
    return nil
end

-- Every hurt NPC heals a little; off-screen resident medics treat their base.
function S.healAll(hours)
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    hours = hours or J.worldHours()
    local hurt, medics = {}, {}
    reg.each(function(record)
        if type(record) ~= "table" or type(record.memory) ~= "table" or record.lifecycle == "dead" then return end
        local resident = record.memory.jimmyResident
        if record.memory.conduct == "medic" and type(resident) == "table" and record.lifecycle ~= "active" then
            medics[resident.baseId] = (medics[resident.baseId] or 0) + 1
        end
        if type(record.memory.jimmyBody) == "table" then hurt[#hurt + 1] = record.uid end
    end)
    local total = 0
    for _, uid in ipairs(hurt) do
        local record = reg.read(uid)
        if record ~= nil then
            reg.update(uid, record.revision, function(x)
                local body = x.memory.jimmyBody
                if type(body) ~= "table" or type(body.injuries) ~= "table" then x.memory.jimmyBody = nil return end
                local resident = x.memory.jimmyResident
                local base = type(resident) == "table" and resident.baseId or nil
                if base ~= nil and (medics[base] or 0) > 0 and x.lifecycle ~= "active" and S.medicTreats(body) then
                    medics[base] = medics[base] - 1
                    S.metrics.medic = (S.metrics.medic or 0) + 1
                end
                local needs = type(x.memory.jimmyNeeds) == "table" and x.memory.jimmyNeeds or {}
                local starving = (tonumber(needs.hunger) or 0) >= 80 or (tonumber(needs.thirst) or 0) >= 80
                    or (tonumber(needs.sickness) or 0) >= 70
                -- (beds a comfort: healing in a bed of their own is quicker, sleeping rough slower, J.restFactor)
                total = total + S.heal(body, hours, (starving and 0.5 or 1) * J.restFactor(resident))
                x.memory.jimmyBody = #body.injuries > 0 and body or nil
            end)
        end
    end
    S.metrics.healed = S.metrics.healed + total
    return total
end

-- Use up one item of a treatment: a sip of a bottle, one use of thread, a suture needle or wipes, else the whole item
-- (taken out of its container, fallback when it doesn't say). Also the medic's supplies from a store (MedicServer.lua).
function S.useItem(item, itemType, fallback)
    local _, fluid = J.call(item, "getFluidContainer")
    local _, amount = J.call(fluid, "getAmount")
    if fluid ~= nil and tonumber(amount) then
        J.call(fluid, "adjustAmount", math.max(0, amount - 0.15))
        if type(sendItemStats) == "function" then pcall(sendItemStats, item) end
    elseif itemType == "Base.Thread" or itemType == "Base.SutureNeedle" or itemType == "Base.AlcoholWipes" then
        J.call(item, "UseAndSync")
    else
        local _, container = J.call(item, "getContainer")
        container = container or fallback
        J.removeItem(container, item)
    end
end

-- Use up a treatment kit from the player's inventory (bags included).
function S.useKit(player, kit, keep)
    local _, inventory = J.call(player, "getInventory")
    for _, itemType in ipairs(kit) do
        local _, item = J.call(inventory, "getFirstTypeRecurse", itemType)
        if item ~= nil and not (keep and keep[itemType]) then S.useItem(item, itemType, inventory) end
    end
end

-- A player treats one wound. Returns the wound's text, or nil and why.
function S.playerTreat(player, args, hours)
    if not enabled() or J.opt("Injuries_Treatment", true) ~= true then return nil, "off" end
    if type(args) ~= "table" or type(args.uid) ~= "string" then return nil, "no_npc" end
    local t = Inj.treatments[args.treatment]
    local reg = actors()
    local record = reg and reg.read(args.uid)
    if t == nil or record == nil or record.lifecycle == "dead" then return nil, "no_npc" end
    if not near(player, record, S.treatTiles) then return nil, "too_far" end
    local key = J.playerKey(player)
    local memory = type(record.memory) == "table" and record.memory or {}
    local captive = type(memory.jimmySurrender) == "table" and J.sameSide(memory.jimmySurrender.by, key)
    local relations = ProjectALife and ProjectALife.Relations
    if not captive and relations and type(relations.playerStance) == "function" then
        local ok, stance = pcall(relations.playerStance, record, player)
        if ok and stance == "hostile" then return nil, "hostile" end
    end
    local body = Inj.body(memory)
    local injury
    for _, i in ipairs(body and body.injuries or {}) do if i.id == tonumber(args.injuryId) then injury = i end end
    if injury == nil or not t.needs(injury) then return nil, "not_needed" end
    local _, inventory = J.call(player, "getInventory")
    local kit = Inj.kitIn(inventory, args.treatment)
    if kit == nil then return nil, "no_kit" end
    S.useKit(player, kit, t.keep)
    S.pending[#S.pending + 1] = { uid = args.uid, set = { id = injury.id, sets = Inj.treatmentSets(args.treatment, kit) } }
    if type(addXp) == "function" and Perks ~= nil then pcall(addXp, player, Perks.Doctor, 5) end
    if type(record.factionId) == "string" and string.sub(record.factionId, 1, 6) ~= "jimmy_" then
        local x, y = J.xy(record.worldPosition)
        J.emit("standingDeed", { key = key, factionId = record.factionId, points = S.treatPoints, kind = "treated",
            x = x, y = y, groupId = memory.groupId, act = "treat", uid = record.uid })
    end
    return Inj.describe(injury, hours or J.worldHours())
end

S.refusals = { off = "IGUI_ALJ_Treat_Refuse_Off", no_npc = "IGUI_ALJ_Treat_Refuse_NoNpc", too_far = "IGUI_ALJ_Treat_Refuse_TooFar",
    hostile = "IGUI_ALJ_Treat_Refuse_Hostile", not_needed = "IGUI_ALJ_Treat_Refuse_NotNeeded", no_kit = "IGUI_ALJ_Treat_Refuse_NoKit" }

J.command("npcTreat", function(player, args)
    local done, why = S.playerTreat(player, args)
    local t = type(args) == "table" and Inj.treatments[args.treatment] or nil
    if done then
        J.notice(player, "IGUI_ALJ_Treat_Done", t and Inj.treatLabel(args.treatment) or J.t("IGUI_ALJ_Treat_Treated"), done)
    elseif S.refusals[why] then
        J.notice(player, S.refusals[why])
    else
        J.notice(player, "IGUI_ALJ_Treat_Refuse_Other", tostring(why))
    end
end)

-- The faction window's report (Residents/FactionPage.lua emits "factionPerson" for each person row): their wounds as
-- the window shows them, { { k = kind, p = part, s = severity, b = bleeding, d = bandaged, st = stitched, sp = splinted,
-- l = bullet lodged, i = infected } }, worst first, and bleeding = true while any wound bleeds.
function S.toReport(row, record, hours)
    if not enabled() or type(row) ~= "table" or type(record) ~= "table" then return end
    local body = Inj.body(record.memory)
    if body == nil then return end
    hours = hours or J.worldHours()
    local out, bleeding = {}, false
    for _, i in ipairs(body.injuries) do
        if type(i) == "table" then
            local b = Inj.bleeding(i, hours)
            if b then bleeding = true end
            out[#out + 1] = { k = i.kind, p = i.part, s = math.floor(tonumber(i.severity) or 0), b = b or nil, d = i.bandaged or nil,
                st = i.stitched or nil, sp = i.splinted or nil, l = i.lodged or nil, i = i.infected or nil, n = #out + 1 }
        end
    end
    table.sort(out, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.n < b.n end)
    for _, w in ipairs(out) do w.n = nil end
    if #out > 0 then row.wounds = out end
    if bleeding then row.bleeding = true end
end
if not Inj.reportHooked then
    Inj.reportHooked = true
    J.on("factionPerson", function(row, record) if Inj.server then Inj.server.toReport(row, record) end end)
end

J.command("npcInjured", function(player, args) S.report(player, args) end)
J.command("npcTreated", function(player, args) S.report(player, args) end)

-- A-Life 1.4: every record's memory.jimmyBody taken off (once a session; nothing writes one there). Returns how many.
function S.clearBodies()
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    local hurt = {}
    pcall(reg.each, function(record)
        if type(record) == "table" and type(record.memory) == "table" and record.memory.jimmyBody ~= nil then hurt[#hurt + 1] = record.uid end
    end)
    local n = 0
    for _, uid in ipairs(hurt) do
        local record = reg.read(uid)
        if record ~= nil then
            reg.update(uid, record.revision, function(x) if type(x.memory) == "table" then x.memory.jimmyBody = nil end end)
            n = n + 1
        end
    end
    S.pending = {}
    if n > 0 then J.log(string.format("injuries: A-Life 1.4 has its own wounds: our wound records cleared from %d NPC(s)", n)) end
    return n
end

S.nextMs = 0
function S.onTick(now)
    if not J.isAuthority() then return end
    if J.alifeWoundsOn() then
        local runtime = ProjectALife.Runtime
        if not S.bodiesCleared and (type(runtime) ~= "table" or runtime.started == true) then
            S.bodiesCleared = true
            pcall(S.clearBodies)
        end
        return
    end
    if not enabled() then return end
    Inj.ensureModules()   -- (a dedicated server runs NPCs too; Inj.onTick doesn't run there)
    now = now or J.nowMs()
    if now < S.nextMs then return end
    S.nextMs = now + 1000
    pcall(S.flush)
end
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() S.onTick() end)
end
if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if not J.isAuthority() or not enabled() then return end
        pcall(S.healAll)
    end)
end

return S
