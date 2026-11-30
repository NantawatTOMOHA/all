-- Injuries (server) on A-Life 1.4 with its own wounds running (Wounds14.lua, W.on): our flags on A-Life's injury list.
--   "npcWound14" { uid, key, kind, from }: A-Life recorded a wound. A bullet wound rolls once whether the bullet stayed in
--     (S.lodgeChance); flags of the wound a hit deepened (`from`) move to its new key. Taken only for a key on A-Life's
--     stored list, and a `from` of the same part and kind that is no longer on it (a deepened wound's old key), so no
--     command can move or copy flags between real wounds. (Players send it too: A-Life runs zombie hits on NPCs where
--     the zombie is, an MP client.) A client's new list reaches the server only with the owner's next report, after the
--     command, so a client's note whose key isn't on the list yet waits (S14.noteMs) and is checked again each tick.
--   "npcTreat14" { uid, key, treatment }: a player disinfects, stitches or takes the bullet out (Treat.lua). Checked as
--     "npcTreat" is: close, not hostile (or surrendered to them), the wound is on A-Life's list and needs it, the kit is
--     there and is used up. A stitch also closes the wound the way A-Life's own dressing does (its b flag, on the body
--     its Watchdog binds, then its applyInjuries and persistInjuries), and hands the closed list to the client that runs
--     the NPC the way A-Life does after its own treatment (Health.syncOwner), or that client's next report undoes it.
--   Every ten game minutes: open wounds that aren't disinfected can get infected (S.infectPerHour, S.infectBandaged when
--     A-Life has them dressed); flags of wounds no longer on A-Life's list go; off-screen resident medics dress one wound
--     at their base (A-Life's own b / sp flags on the stored list, read when the body loads).
-- Writes are queued and made on the next tick (never inside A-Life's own update of the record).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
require "ProjectALifeJimmy/Features/Injuries/Server"
require "ProjectALifeJimmy/Features/Injuries/Wounds14"
local J = ProjectALifeJimmy
local Inj = J.Injuries
local S = Inj.server
local W = J.Wounds14

local S14 = { pending = {}, notes = {}, noteMs = 30000, noteMax = 64, nextMs = 0, metrics = { lodged = 0, treated = 0, infected = 0, medic = 0, pruned = 0 } }
W.server = S14

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function nearPlayer(player, record, tiles)
    if player == nil or not J.isMultiplayer() then return true end
    local x, y = J.xy(record.worldPosition)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    return x ~= nil and tonumber(px) ~= nil and (x - px) ^ 2 + (y - py) ^ 2 <= tiles * tiles
end

-- The A-Life entry with this key in a memory's stored list, or nil.
function S14.entry(memory, key)
    local list = type(memory) == "table" and memory.injuries or nil
    for _, i in ipairs(type(list) == "table" and list or {}) do
        if type(i) == "table" and W.key(i) == key then return i end
    end
    return nil
end

-- Queue a change to one wound's flags: fn(flags, extra) edits them in place.
function S14.queue(uid, key, fn) S14.pending[#S14.pending + 1] = { uid = uid, key = key, fn = fn } end

local function extraOf(memory)
    local extra = type(memory.jimmyWoundExtra) == "table" and memory.jimmyWoundExtra or {}
    extra.w = type(extra.w) == "table" and extra.w or {}
    return extra
end
local function store(memory, extra)
    memory.jimmyWoundExtra = not J.isEmpty(extra.w) and extra or nil
end

function S14.flush(now)
    local reg = actors()
    if reg == nil then return 0 end
    S14.retryNotes(reg, now or J.nowMs())
    if #S14.pending == 0 then return 0 end
    local queue = S14.pending
    S14.pending = {}
    local done = 0
    for _, item in ipairs(queue) do
        local record = reg.read(item.uid)
        if record ~= nil and record.lifecycle ~= "dead" then
            reg.update(item.uid, record.revision, function(x)
                x.memory = type(x.memory) == "table" and x.memory or {}
                local extra = extraOf(x.memory)
                local flags = extra.w[item.key] or {}
                item.fn(flags, extra)
                extra.w[item.key] = not J.isEmpty(flags) and flags or nil
                store(x.memory, extra)
            end)
            done = done + 1
        end
    end
    return done
end

-- Rolls (tests replace them).
function S14.lodgeRoll() return S.lodgeRoll() end
function S14.infectRoll() return S.infectRoll() end

-- A key's part and kind (W.key without its hour).
function S14.woundOf(key) return type(key) == "string" and string.match(key, "^(.*)|[^|]*$") or nil end

-- Take a noted wound whose key is on the stored list: the lodge roll, and the flags of a deepened wound's old key.
function S14.takeNote(memory, uid, key, from)
    -- (A-Life 1.5 heals its companions itself: no lodged bullet or other flag of ours on them, J.alifeCompanion)
    if J.alifeCompanion(memory) then return nil, "companion" end
    local entry = S14.entry(memory, key)
    if entry == nil then return nil, "no_wound" end
    if from ~= nil and (S14.entry(memory, from) ~= nil or S14.woundOf(from) ~= S14.woundOf(key)) then from = nil end
    local bullet = entry.k == "bullet"
    local lodged = bullet and S14.lodgeRoll() <= S.lodgeChance
    S14.queue(uid, key, function(flags, extra)
        if from ~= nil and type(extra.w[from]) == "table" then
            for k, v in pairs(extra.w[from]) do if flags[k] == nil then flags[k] = v end end
            extra.w[from] = nil
        end
        if bullet and flags.shot == nil then
            flags.shot = true
            if lodged then flags.lodged = true S14.metrics.lodged = S14.metrics.lodged + 1 end
        end
    end)
    return true
end

-- Notes from clients still waiting for their key: taken once the owner's report brings it, dropped when they expire.
function S14.retryNotes(reg, now)
    if #S14.notes == 0 then return 0 end
    local kept, taken = {}, 0
    for _, note in ipairs(S14.notes) do
        local record = reg.read(note.uid)
        if record ~= nil and record.lifecycle ~= "dead" and now <= note.untilMs then
            local memory = type(record.memory) == "table" and record.memory or {}
            if S14.takeNote(memory, note.uid, note.key, note.from) then taken = taken + 1 else kept[#kept + 1] = note end
        end
    end
    S14.notes = kept
    return taken
end

function S14.noteWound(player, args)
    if not W.on() or type(args) ~= "table" or type(args.uid) ~= "string" or type(args.key) ~= "string" then return nil, "off" end
    local reg = actors()
    local record = reg and reg.read(args.uid)
    if record == nil or record.lifecycle == "dead" then return nil, "no_npc" end
    if not nearPlayer(player, record, S.nearTiles) then return nil, "too_far" end
    local memory = type(record.memory) == "table" and record.memory or {}
    local from = type(args.from) == "string" and args.from ~= args.key and args.from or nil
    local done, why = S14.takeNote(memory, args.uid, args.key, from)
    if done or player == nil then return done, why end
    if #S14.notes >= S14.noteMax then return nil, "busy" end
    S14.notes[#S14.notes + 1] = { uid = args.uid, key = args.key, from = from, untilMs = J.nowMs() + S14.noteMs }
    return nil, "waiting"
end

-- A stitch closes the wound on the body A-Life binds (as its splint and dressing do), so it stops bleeding there.
function S14.close(uid, key)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = type(watchdog) == "table" and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local health = ProjectALife and ProjectALife.Health
    local _, data = J.call(binding and binding.shell, "getModData")
    if type(data) ~= "table" or type(health) ~= "table" or type(health.injuriesOf) ~= "function" then return false end
    if type(health.refreshInjuries) == "function" then pcall(health.refreshInjuries, data) end
    local list = health.injuriesOf(binding.shell, data)
    for _, i in ipairs(type(list) == "table" and list or {}) do
        if W.key(i) == key and i.b ~= true then
            i.b = true
            if type(health.applyInjuries) == "function" and type(health.worldHours) == "function" then
                pcall(health.applyInjuries, data, list, health.worldHours())
            end
            if type(health.persistInjuries) == "function" then pcall(health.persistInjuries, data) end
            if type(health.syncOwner) == "function" then pcall(health.syncOwner, binding.shell) end
            return true
        end
    end
    return false
end

-- A player treats one of A-Life's wounds with one of ours. Returns the wound's text, or nil and why.
function S14.playerTreat(player, args, hours)
    if not W.on() or J.opt("Injuries_Treatment", true) ~= true then return nil, "off" end
    if type(args) ~= "table" or type(args.uid) ~= "string" or type(args.key) ~= "string" then return nil, "no_npc" end
    local t = W.treatments[args.treatment]
    local reg = actors()
    local record = reg and reg.read(args.uid)
    if t == nil or t.route ~= "ours" or record == nil or record.lifecycle == "dead" then return nil, "no_npc" end
    if not nearPlayer(player, record, S.treatTiles) then return nil, "too_far" end
    local key = J.playerKey(player)
    local memory = type(record.memory) == "table" and record.memory or {}
    local captive = type(memory.jimmySurrender) == "table" and J.sameSide(memory.jimmySurrender.by, key)
    local relations = ProjectALife and ProjectALife.Relations
    if not captive and relations and type(relations.playerStance) == "function" then
        local ok, stance = pcall(relations.playerStance, record, player)
        if ok and stance == "hostile" then return nil, "hostile" end
    end
    local raw = S14.entry(memory, args.key)
    local view = raw and W.view({ raw }, hours, memory).injuries[1] or nil
    if view == nil or not t.needs(view) then return nil, "not_needed" end
    local _, inventory = J.call(player, "getInventory")
    local kit = W.kitIn(inventory, args.treatment)
    if kit == nil then return nil, "no_kit" end
    S.useKit(player, kit, t.keep)
    local sets = W.sets[args.treatment] or {}
    S14.queue(args.uid, args.key, function(flags)
        for k, v in pairs(sets) do flags[k] = v or nil end
    end)
    if args.treatment == "stitch" then pcall(S14.close, args.uid, args.key) end
    S14.metrics.treated = S14.metrics.treated + 1
    if type(addXp) == "function" and Perks ~= nil then pcall(addXp, player, Perks.Doctor, 5) end
    if type(record.factionId) == "string" and string.sub(record.factionId, 1, 6) ~= "jimmy_" then
        local x, y = J.xy(record.worldPosition)
        J.emit("standingDeed", { key = key, factionId = record.factionId, points = S.treatPoints, kind = "treated",
            x = x, y = y, groupId = memory.groupId, act = "treat", uid = record.uid })
    end
    return J.t("IGUI_ALJ_Injury_Wound", Inj.kindLabel(view.kind), Inj.partLabel(view.part))
end

-- Ten minutes on one record (in place): flags of wounds A-Life no longer has go; open wounds may get infected.
function S14.age(memory, hours)
    local extra = extraOf(memory)
    local keys, n = {}, 0
    for _, i in ipairs(type(memory.injuries) == "table" and memory.injuries or {}) do
        if type(i) == "table" then keys[W.key(i)] = i end
    end
    for key in pairs(extra.w) do
        if keys[key] == nil then extra.w[key] = nil n = n + 1 end
    end
    S14.metrics.pruned = S14.metrics.pruned + n
    local dt = math.max(0, hours - (tonumber(extra.lastHours) or hours))
    extra.lastHours = hours
    if dt > 0 and J.opt("Injuries_WoundInfection", true) == true then
        for key, i in pairs(keys) do
            local flags = extra.w[key] or {}
            if W.openKinds[i.k] and not flags.disinfected and not flags.infected then
                local perHour = i.b == true and S.infectBandaged or S.infectPerHour
                if S14.infectRoll() < 1 - (1 - perHour) ^ dt then
                    flags.infected = true
                    extra.w[key] = flags
                    S14.metrics.infected = S14.metrics.infected + 1
                end
            end
        end
    end
    if J.isEmpty(extra.w) and J.isEmpty(keys) then memory.jimmyWoundExtra = nil else memory.jimmyWoundExtra = extra end
end

-- An off-screen medic at a base dresses one of A-Life's stored wounds: a bleeding one first, else a break splinted.
function S14.medicTreats(list)
    local kinds = ProjectALife and ProjectALife.Wounds and ProjectALife.Wounds.kinds or Inj.kinds
    for _, i in ipairs(list) do
        local k = kinds[i.k]
        if k ~= nil and k.bleed ~= nil and i.b ~= true then i.b = true return "bandage" end
    end
    for _, i in ipairs(list) do
        if i.k == "fracture" and i.sp ~= true then i.sp = true return "splint" end
    end
    return nil
end

function S14.tenMinutes(hours)
    local reg = actors()
    if not W.on() or reg == nil or type(reg.each) ~= "function" then return 0 end
    hours = hours or J.worldHours()
    pcall(S14.flush)   -- (notes and writes still queued land before the old keys are pruned)
    local hurt, medics = {}, {}
    pcall(reg.each, function(record)
        if type(record) ~= "table" or type(record.memory) ~= "table" or record.lifecycle == "dead" then return end
        local resident = record.memory.jimmyResident
        if record.memory.conduct == "medic" and type(resident) == "table" and record.lifecycle ~= "active" then
            medics[resident.baseId] = (medics[resident.baseId] or 0) + 1
        end
        if J.alifeCompanion(record.memory) then
            if record.memory.jimmyWoundExtra ~= nil then hurt[#hurt + 1] = record.uid end   -- (flags from before go)
        elseif type(record.memory.injuries) == "table" or record.memory.jimmyWoundExtra ~= nil then
            hurt[#hurt + 1] = record.uid
        end
    end)
    for _, uid in ipairs(hurt) do
        local record = reg.read(uid)
        if record ~= nil then
            reg.update(uid, record.revision, function(x)
                if J.alifeCompanion(x.memory) then x.memory.jimmyWoundExtra = nil return end
                local resident = x.memory.jimmyResident
                local base = type(resident) == "table" and resident.baseId or nil
                if base ~= nil and (medics[base] or 0) > 0 and x.lifecycle ~= "active" and type(x.memory.injuries) == "table"
                        and S14.medicTreats(x.memory.injuries) then
                    medics[base] = medics[base] - 1
                    S14.metrics.medic = S14.metrics.medic + 1
                end
                S14.age(x.memory, hours)
            end)
        end
    end
    return #hurt
end

J.command("npcWound14", function(player, args) S14.noteWound(player, args) end)
J.command("npcTreat14", function(player, args)
    local done, why = S14.playerTreat(player, args)
    if done then
        J.notice(player, "IGUI_ALJ_Treat_Done", Inj.treatLabel(type(args) == "table" and args.treatment or nil), done)
    elseif S.refusals[why] then
        J.notice(player, S.refusals[why])
    else
        J.notice(player, "IGUI_ALJ_Treat_Refuse_Other", tostring(why))
    end
end)

function S14.onTick(now)
    if not J.isAuthority() or not W.on() then return end
    now = now or J.nowMs()
    if now < S14.nextMs then return end
    S14.nextMs = now + 1000
    pcall(S14.flush, now)
end
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() S14.onTick() end)
end
if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if not J.isAuthority() or not W.on() then return end
        pcall(S14.tenMinutes)
    end)
end

return S14
