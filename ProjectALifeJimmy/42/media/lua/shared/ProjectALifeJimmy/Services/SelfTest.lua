-- Self-test (admin): [A-Life Jimmy] > Debug > Run self-test. Runs our health features for real on
-- the NPCs near the admin, in the running game, and logs each step:
--   [ALIFE-JIMMY] self-test: PASS|FAIL|WARN|SKIP <step> - <detail>
-- to console.txt and to Zomboid/Lua/alj_selftest.txt on the machine that ran it. The offline tests
-- can't see what only the game does (A-Life calling our modules, an NPC walking over with a bandage).
-- It runs where the NPCs' AI runs (single player, or the admin's own client in MP); record changes
-- go through the server (server Services/SelfTestServer.lua), which saves the fields first and puts them
-- back at the end. What it can't undo: a bandage an NPC used, a little health lost to bleeding. (The patient's own
-- dressings, taken for "medic comes", go back when the step ends and again in the undo step; a crash in between loses them.)
-- "Wound nearest NPC" gives one NPC a few wounds to try Medical Check on ("Undo" clears them).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Services/ClothingSlots"
local J = ProjectALifeJimmy

local T = { radius = 30, tickMs = 250, fileName = "alj_selftest.txt", active = nil, queue = {} }
J.SelfTest = T

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

function T.shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

function T.read(uid)
    local reg = actors()
    return reg and reg.read(uid) or nil
end

function T.send(player, command, args)
    if J.isMultiplayerClient() then
        if type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, command, args or {}) end
    elseif J.commands[command] then
        J.commands[command](player, args or {})
    end
end

-- Ask the server something (server Services/SelfTestServer.lua S.answer); the answer lands in
-- ctx.answers[id]. Single player answers on the spot.
T.pending, T.nextId = {}, 0
function T.ask(ctx, what, args)
    T.nextId = T.nextId + 1
    local id = "q" .. T.nextId
    ctx.answers = ctx.answers or {}
    if J.isMultiplayerClient() then
        T.pending[id] = ctx
        T.send(ctx.player, "selftest_query", { id = id, what = what, args = args or {} })
    else
        local srv = J.SelfTestServer
        local ok, result = pcall(function() return srv and srv.answer(ctx.player, what, args or {}) end)
        ctx.answers[id] = { result = ok and result or nil, error = not ok and tostring(result) or nil }
    end
    return id
end

if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        if module ~= J.MODULE or command ~= "selftest_reply" or type(args) ~= "table" then return end
        local ctx = T.pending[args.id]
        T.pending[args.id] = nil
        if ctx then ctx.answers = ctx.answers or {} ctx.answers[args.id] = { result = args.result, error = args.error } end
    end)
end

-- A step that asks the server and judges the answer: judge(ctx, result) -> status, detail.
local function asking(id, what, argsFn, judge, extra)
    local step = { id = id, timeoutMs = 10000,
        start = function(ctx) ctx[id] = T.ask(ctx, what, argsFn and argsFn(ctx) or {}) end,
        check = function(ctx)
            local a = ctx.answers and ctx.answers[ctx[id]]
            if a == nil then return nil end
            if a.error then return "FAIL", "server error: " .. a.error end
            return judge(ctx, a.result)
        end,
        onTimeout = function() return "no answer from the server" end }
    for k, v in pairs(extra or {}) do step[k] = v end
    return step
end

local function nameOf(record)
    return J.nameOf(record, record and record.uid or "?")
end

local function note(player, key, ...)
    J.call(player, "setHaloNote", J.t(key, ...), 200, 220, 120, 400)
end

-- Loaded NPCs this machine runs, nearest first: { { uid, record, shell, d2 } }.
function T.subjects(player, radius)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local out = {}
    if not tonumber(px) then return out end
    radius = radius or T.radius
    for _, uid in ipairs(J.aiUids()) do
        local record, shell = T.read(uid), T.shellOf(uid)
        local x, y = J.xy(record and record.worldPosition)
        local _, sx = J.call(shell, "getX")
        local _, sy = J.call(shell, "getY")
        x, y = tonumber(sx) or x, tonumber(sy) or y
        local _, dead = J.call(shell, "isDead")
        if record ~= nil and shell ~= nil and record.lifecycle ~= "dead" and dead ~= true and x ~= nil then
            local d2 = (x - px) ^ 2 + (y - py) ^ 2
            if d2 <= radius * radius then out[#out + 1] = { uid = uid, record = record, shell = shell, d2 = d2 } end
        end
    end
    -- nearest first, but anyone fighting after everyone who isn't (they won't bandage mid-fight)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local states = decisions and type(decisions.states) == "table" and decisions.states or {}
    for _, s in ipairs(out) do s.fighting = type(states[s.uid]) == "table" and states[s.uid].kind == "combat" end
    table.sort(out, function(a, b) if a.fighting ~= b.fighting then return b.fighting end return a.d2 < b.d2 end)
    return out
end

-- The wound on uid matching part and kind, from the record as this machine sees it.
function T.woundOn(uid, part, kind)
    local inj = J.Injuries
    local record = T.read(uid)
    local body = inj and record and inj.body(record.memory)
    for _, i in ipairs(body and type(body.injuries) == "table" and body.injuries or {}) do
        if i.part == part and i.kind == kind then return i end
    end
    return nil
end

-- A body part with no deep wound yet, so the test's wound is new (not an old one deepened).
function T.freePart(uid, preferred)
    local order = { preferred, "leg_l", "leg_r", "arm_l", "arm_r", "torso" }
    for _, part in ipairs(order) do if T.woundOn(uid, part, "deep") == nil then return part end end
    return preferred
end

-- What the test may change on an NPC, as this machine sees it (for checking the undo).
function T.fieldsOf(uid)
    local record = T.read(uid)
    local memory = record and record.memory
    local inj, N, Z = J.Injuries, J.Needs, J.ZombieBites
    local body = inj and inj.body(memory)
    local wounds = {}
    for _, i in ipairs(body and type(body.injuries) == "table" and body.injuries or {}) do wounds[#wounds + 1] = tostring(i.part) .. "/" .. tostring(i.kind) end
    table.sort(wounds)
    local grief = Z and Z.field(memory, "jimmyGrief") or nil
    local inf = Z and Z.infection(memory) or nil
    local needs = N and N.needs(memory) or nil
    return { wounds = table.concat(wounds, ","), infection = inf and tostring(inf.turnAtHours) or "none",
        grief = type(grief) == "table" and tostring(grief.name) or "none",
        needs = type(needs) == "table" and needs.hunger == 85 and needs.stress == 78 and "test values" or "own" }
end

function T.fieldsDiffer(before, now)
    local out = {}
    for _, k in ipairs({ "wounds", "infection", "grief", "needs" }) do
        if before[k] ~= now[k] then out[#out + 1] = k .. ": was " .. before[k] .. ", now " .. now[k] end
    end
    return out
end

-- Why an NPC might not have bandaged: what A-Life has them doing, and their wound state.
function T.explain(uid, shell)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    local order = decisions and type(decisions.orders) == "table" and decisions.orders[uid] or nil
    local inj = J.Injuries
    local record = T.read(uid)
    local body = inj and inj.body(record and record.memory)
    local bleeding = 0
    for _, i in ipairs(body and type(body.injuries) == "table" and body.injuries or {}) do if inj.bleeding(i) then bleeding = bleeding + 1 end end
    local _, data = J.call(shell, "getModData")
    local memory = record and type(record.memory) == "table" and record.memory or {}
    local task = type(memory.jimmyTask) == "table" and (memory.jimmyTask.kind or memory.jimmyTask.id) or nil
    -- ("carries a dressing": one in their inventory, what self-care or a medic would use; not a bandage on them now)
    local dressing, dressingType
    if inj then dressing, dressingType = inj.dressingIn(shell) end
    return string.format("doing: %s/%s, order: %s, task: %s, bleeding wounds: %d, bandaging now: %s, carries a dressing: %s",
        tostring(type(state) == "table" and state.kind or "-"), tostring(type(state) == "table" and state.intent or "-"),
        tostring(type(order) == "table" and order.kind or "none"), tostring(task or "none"), bleeding,
        tostring(type(data) == "table" and data.ProjectALifeHealDoneAtMs ~= nil),
        shell == nil and "? (not on screen)" or (dressing ~= nil and ("yes (" .. tostring(dressingType) .. ")") or "no"))
end

local function has(list, fn)
    for _, v in ipairs(list or {}) do if fn(v) then return true end end
    return false
end

local function moodles(uid, shell)
    local out = {}
    local record = T.read(uid)
    for _, provider in ipairs(J.moodleProviders or {}) do
        local ok, list = pcall(provider, record, shell)
        for _, m in ipairs(ok and type(list) == "table" and list or {}) do out[#out + 1] = m end
    end
    return out
end

-- ---------------------------------------------------------------- the steps
-- Each: { id, needs = feature id (skipped when off), start(ctx) -> nil | status, detail,
--         check(ctx, elapsedMs) -> nil (keep waiting) | status, detail; timeoutMs, onTimeout(ctx) -> detail,
--         required = true: a FAIL stops the run (restore still happens) }.
local Steps = {}
T.steps = Steps

-- With A-Life's own wounds on (1.4+), our wound layer stands down (Injuries.onTick, Wounds14): its steps skip.
function T.ourWoundsStandDown()
    if type(J.alifeWoundsOn) == "function" and J.alifeWoundsOn() then return "A-Life's own wounds are on: ours stand down" end
    return nil
end

Steps[#Steps + 1] = { id = "hooks", start = function()
    local broken = {}
    for feature, why in pairs(J.status or {}) do
        local w = tostring(why)
        if w ~= "ok" and string.sub(w, 1, 3) ~= "off" then broken[#broken + 1] = feature .. " (" .. tostring(why) .. ")" end
    end
    table.sort(broken)
    local off = {}
    for _, f in ipairs({ "injuries", "needs", "zombie_bites", "residents", "intimidation" }) do
        if not J.enabled(f) then off[#off + 1] = f end
    end
    local tail = #off > 0 and ("; switched off in sandbox: " .. table.concat(off, ", ")) or ""
    if #broken > 0 then return "FAIL", "A-Life hooks missing: " .. table.concat(broken, ", ") .. tail end
    return "PASS", "every A-Life hook in place" .. tail
end }

Steps[#Steps + 1] = { id = "modules registered", start = function()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.modules) ~= "table" then return "SKIP", "this A-Life has no module registry (old way runs)" end
    local profiles = ProjectALife.BehaviorProfiles
    local missing = {}
    for _, id in ipairs(J.moduleIds or {}) do
        local listed = false
        for _, p in ipairs(profiles and type(profiles.definitions) == "table" and profiles.definitions or {}) do
            if type(p.overlays) == "table" and p.overlays[id] then listed = true end
        end
        if registry.modules[id] == nil then missing[#missing + 1] = id .. " (not registered)"
        elseif not listed then missing[#missing + 1] = id .. " (in no behaviour profile)" end
    end
    if #(J.moduleIds or {}) == 0 then return "FAIL", "none of our modules registered" end
    if #missing > 0 then return "FAIL", table.concat(missing, ", ") end
    return "PASS", table.concat(J.moduleIds, ", ")
end }

-- The day module (Residents/DayActs.lua) is registered with A-Life whether or not the day plan is on (the mover registers
-- it lazily); the option says whether it plays anything (off: a sleeper sits in A-Life's pose, as in Phase 1). On, the
-- day plan (DayPlan.lua, S3) writes the blocks in either shift mode, so clock watches don't matter any more.
Steps[#Steps + 1] = { id = "day: module registered", needs = "residents", start = function(ctx)
    local R = J.Residents
    local D = R and R.dayActs
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if D == nil then return "FAIL", "Residents/DayActs.lua isn't loaded" end
    local on = R.dayPlanOn()
    T.info(ctx, string.format("day: Residents_DayPlan is %s (%s)", on and "on" or "off",
        on and "the day plan writes the blocks - sleep, naps, meals, relaxing, reading, smoking, exercise - in either shift mode"
            or (R.bedsOn() and "the schedule's sleep blocks still lie in bed or doze (Residents_Beds)" or "sleepers sit in A-Life's pose, as in Phase 1")))
    if type(registry) ~= "table" or type(registry.modules) ~= "table" then return "SKIP", "this A-Life has no module registry" end
    local module = registry.modules[D.module]
    if module == nil then return "FAIL", D.module .. " isn't in A-Life's module registry" end
    local m = D.metrics
    return "PASS", string.format("%s registered (priority %s); played %d, stopped %d, adopted %d, refused %d, threats %d, alarms %d, changed at half time %d",
        D.module, tostring(module.priority), m.played, m.stopped, m.adopted, m.refused, m.threat, m.alarm or 0, m.changed or 0)
end }

-- Sleeping in beds (Residents/BedAssign.lua, DayActs.lua): how many residents this machine runs have a bed place, how
-- each sleeper's body is (the pose their task line reads), and what the day module did with beds so far.
Steps[#Steps + 1] = { id = "beds: sleepers in their beds", needs = "residents", start = function(ctx)
    local R = J.Residents
    local D = R and R.dayActs
    if D == nil or R.bedGroups == nil or type(R.dayBlock) ~= "function" then return "FAIL", "Residents/Beds.lua or DayActs.lua isn't loaded" end
    T.info(ctx, string.format("beds: Residents_Beds is %s, Residents_DayPlan %s", R.bedsOn() and "on" or "off", R.dayPlanOn() and "on" or "off"))
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local read = reg and (type(reg.peek) == "function" and reg.peek or reg.read) or nil
    local total, placed = 0, 0
    for _, uid in ipairs(type(read) == "function" and J.aiUids() or {}) do
        local ok, record = pcall(read, uid)
        local res = ok and R.residentOf(record) or nil
        if res ~= nil then
            total = total + 1
            if type(res.bed) == "table" then placed = placed + 1 end
            local day = R.liveDay(record)
            if day ~= nil and day.act == "sleep" then
                T.info(ctx, string.format("beds: %s - sleep block%s, pose %s", J.nameOf(record, tostring(uid)),
                    type(day.furn) == "table" and string.format(" in bed %s place %s", tostring(day.furn.key), tostring(day.furn.place)) or " (no bed: the doze)",
                    tostring(R.sleepPose(record) or "none")))
            end
        end
    end
    local m = D.metrics
    return "PASS", string.format("%d of %d residents run here have a bed place; got into bed %d, dozed instead %d, got up for a talk %d",
        placed, total, m.beds or 0, m.floor or 0, m.talk or 0)
end }

-- Every text the health features show exists in the translation files (else players see raw keys).
Steps[#Steps + 1] = { id = "translations", start = function()
    local keys, missing = {}, {}
    local function add(t) for _, v in pairs(t or {}) do if type(v) == "string" then keys[#keys + 1] = v elseif type(v) == "table" then add(v) end end end
    local inj, N, Z = J.Injuries, J.Needs, J.ZombieBites
    if inj then add(inj.kindKeys) add(inj.partKeys) add(inj.treatKeys) if inj.medical then add(inj.medical.names) add(inj.medical.woundNames) end end
    if N then add(N.wordKeys) end
    if Z then for _, st in ipairs(Z.stages) do keys[#keys + 1] = st[4] end end
    for _, k in ipairs({ "IGUI_ALJ_SelfTest_Done", "IGUI_ALJ_Module_DressWounds", "IGUI_ALJ_Module_TendWounded", "IGUI_ALJ_Module_RestAtPost",
        "IGUI_ALJ_Module_ResidentPost", "IGUI_ALJ_ZombieBites_Tag", "IGUI_ALJ_Medical_Title" }) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do if J.t(k) == k then missing[#missing + 1] = k end end
    local lines = { "IGUI_ALJ_Injury_Call", "IGUI_ALJ_Injury_Answer" }
    for _, kind in ipairs({ "Delirious", "Feverish", "Sick", "Starving", "Parched", "Pain", "Exhausted", "Grief", "Stressed", "Drunk",
        "Queasy", "Hungry", "Thirsty", "Tired", "Anxious" }) do lines[#lines + 1] = "IGUI_ALJ_MoodleLine_" .. kind end
    for _, prefix in ipairs(lines) do if #J.lines(prefix) == 0 then missing[#missing + 1] = prefix .. "_1.." end end
    if #missing > 0 then return "FAIL", #missing .. " missing: " .. table.concat(missing, ", ") end
    return "PASS", #keys .. " texts and " .. #lines .. " sets of lines found"
end }

-- Daily routines fire by the game clock's hour (GameTime.getTimeOfDay), which offline tests can only stub.
Steps[#Steps + 1] = { id = "game clock", start = function()
    local t = J.timeOfDay()
    if type(t) == "number" and t >= 0 and t < 24 then
        return "PASS", string.format("time of day %.2f h, world hour %.1f (daily routines read these)", t, J.worldHours())
    end
    return "FAIL", "the time of day read as " .. tostring(t)
end }

-- Store kinds sort items by the game's own display categories: check them on real items (nothing is placed anywhere).
Steps[#Steps + 1] = { id = "store kinds", start = function()
    local K = J.StoreKinds
    if K == nil or type(instanceItem) ~= "function" then return "SKIP", "no item factory here" end
    local expect = { { "Base.Axe", "tools" }, { "Base.Saw", "tools" }, { "Base.Plank", "materials" }, { "Base.Nails", "materials" },
        { "Base.Pistol", "weapons" }, { "Base.BaseballBat", "weapons" }, { "Base.Trumpet", "weapons" }, { "Base.Bullets9mmBox", "ammo" },
        { "Base.Bandage", "medical" }, { "Base.TinnedBeans", "food" }, { "Base.WaterBottle", "food" },
        { "Base.Hat_BaseballCap", "clothing" }, { "Base.Tshirt_DefaultTEXTURE", "clothing" }, { "Base.Shoes_Black", "clothing" },
        { "Base.Bag_Schoolbag", false } }   -- (a bag is no store clothing: a container, worn on the back)
    local wrong, n = {}, 0
    for _, e in ipairs(expect) do
        local ok, item = pcall(instanceItem, e[1])
        if ok and item ~= nil then
            n = n + 1
            local got = K.of(item)
            if (got or false) ~= e[2] then wrong[#wrong + 1] = e[1] .. " is " .. tostring(got) .. " (want " .. tostring(e[2]) .. ")" end
        end
    end
    if n == 0 then return "SKIP", "couldn't make the test items" end
    if #wrong > 0 then return "FAIL", table.concat(wrong, ", ") end
    return "PASS", n .. " items sorted into the right stores"
end }

-- Clothes from a Clothing store go by the game's body locations (42.13+: ItemBodyLocation objects, "base:hat" as text):
-- the location keys and slots, and the exclusive pairs the clothes picker drops profile clothes by.
Steps[#Steps + 1] = { id = "clothing slots", start = function()
    local S = J.ClothingSlots
    if S == nil or type(instanceItem) ~= "function" then return "SKIP", "no item factory here" end
    local wrong = {}
    for _, e in ipairs({ { "Base.Hat_BaseballCap", "hat", "head" }, { "Base.Tshirt_DefaultTEXTURE", "tshirt", "torso" },
            { "Base.Shoes_Black", "shoes", "feet" } }) do
        local ok, item = pcall(instanceItem, e[1])
        local key, group
        if ok and item ~= nil then key, group = S.ofItem(item) end
        if key ~= e[2] or group ~= e[3] then wrong[#wrong + 1] = e[1] .. " is " .. tostring(key) .. "/" .. tostring(group) end
        local _, typeKey = S.whereOfType(e[1])
        if typeKey ~= e[2] then wrong[#wrong + 1] = e[1] .. " (by type) is " .. tostring(typeKey) end
    end
    local bodyLocation = rawget(_G, "ItemBodyLocation")
    if type(bodyLocation) == "table" or type(bodyLocation) == "userdata" then
        local okHat, hat = pcall(function() return bodyLocation.HAT end)
        local okFull, full = pcall(function() return bodyLocation.FULL_HAT end)
        if okHat and okFull and hat ~= nil and full ~= nil then
            if not S.clash(hat, full) then wrong[#wrong + 1] = "a hat and a full hat don't clash" end
            if S.clash(hat, bodyLocation.SHOES) then wrong[#wrong + 1] = "a hat and shoes clash" end
        end
    end
    if #wrong > 0 then return "FAIL", table.concat(wrong, ", ") end
    return "PASS", "hat / t-shirt / shoes in their slots, a hat and a full hat clash"
end }

-- Residents take only rounds that fit their gun (the gun's AmmoType item key and AmmoBox, and with Guns of Marz's framework
-- the rest of its calibre family) and count a box by its script
-- (a mod's tags, the open-box recipe): both read the game's own objects, which offline tests can only stub.
Steps[#Steps + 1] = { id = "ammo fits", start = function()
    local W = J.GiftWorth
    if W == nil or type(instanceItem) ~= "function" then return "SKIP", "no item factory here" end
    W.ammoKnown, W.roundsKnown = {}, {}
    local pistol = W.ammoOf("Base.Pistol")
    if pistol == nil then return "FAIL", "Base.Pistol's ammo can't be read (getAmmoType():getItemKey())" end
    local wrong = {}
    if pistol.key ~= "Base.Bullets9mm" then wrong[#wrong + 1] = "pistol round " .. tostring(pistol.key) end
    if pistol.box ~= "Base.Bullets9mmBox" or pistol.perBox ~= 50 then wrong[#wrong + 1] = "pistol box " .. tostring(pistol.box) .. " x" .. tostring(pistol.perBox) end
    local carton = W.rounds("Base.Bullets9mmCarton")
    if carton ~= 600 then wrong[#wrong + 1] = "9mm carton " .. tostring(carton) .. " rounds (want 600)" end
    local okS, manager = false, nil
    if type(getScriptManager) == "function" then okS, manager = pcall(getScriptManager) end
    local _, marz = J.call(okS and manager or nil, "FindItem", "MarzGuns.9x19_Box")
    local extra = ""
    if marz ~= nil then
        local n = W.rounds("MarzGuns.9x19_Box")
        if n ~= 50 then wrong[#wrong + 1] = "Guns of Marz 9x19 box " .. tostring(n) .. " rounds (want 50, its tag)" end
        extra = ", Guns of Marz boxes read from their tags"
    end
    if W.families() ~= nil then   -- (Guns of Marz's framework: a vanilla pistol loads its 9x19 too)
        if not (pistol.rounds and pistol.rounds["SWMG.9x19_Bullet"]) or W.fitStep("MarzGuns.9x19_Box", nil, pistol) ~= "box"
            or W.fitStep("SWMG.9x19_Bullet", nil, pistol) ~= "loose" then
            wrong[#wrong + 1] = "pistol's calibre family " .. tostring(pistol.family) .. " doesn't take SWMG.9x19_Bullet / MarzGuns.9x19_Box"
        else
            extra = extra .. ", the pistol takes its family " .. tostring(pistol.family) .. " (Guns of Marz 9x19 rounds and boxes)"
        end
    end
    if #wrong > 0 then return "FAIL", table.concat(wrong, ", ") end
    return "PASS", "a pistol takes Base.Bullets9mm and Base.Bullets9mmBox (50), a carton is 600" .. extra
end }

-- Residents stored (dormant) at your bases: would they wake at home now, and if not why - a dry run on the server
-- (Residents' R.wakeCheck, Services/SelfTestServer "wake"); nothing changes. Before "test NPCs": stored residents are
-- never near, and this is the step to run when they're missing.
function T.judgeWake(ctx)
    local a = ctx.answers and ctx.answers[ctx.wakeQ]
    if a == nil then return nil end
    if a.error then return "FAIL", "server error: " .. a.error end
    local r = type(a.result) == "table" and a.result or {}
    if r.unavailable then return "SKIP", "Residents isn't loaded on the server side here" end
    local list = type(r.list) == "table" and r.list or {}
    if #list == 0 then return "PASS", "none of your residents is stored (dormant)" end
    local parts, bad = {}, false
    for _, e in ipairs(list) do
        local where = e.x and (" at " .. e.x .. "," .. e.y) or ""
        local near = e.nearest and ("; nearest player " .. e.nearest .. " tiles" .. (e.nearest > (r.reach or 60) and (", A-Life only tries within " .. tostring(r.reach or 60)) or ""))
            or "; no player online"
        parts[#parts + 1] = tostring(e.name) .. " (" .. tostring(e.base) .. where .. "): "
            .. (e.wake and ("would wake now (" .. tostring(e.text) .. ")") or ("not yet - " .. tostring(e.text))) .. near
        if e.why == "unavailable" or e.why == "error" then bad = true end
    end
    return bad and "FAIL" or "PASS", #list .. " stored: " .. table.concat(parts, " | ")
end

Steps[#Steps + 1] = { id = "residents wake at home", needs = "residents", timeoutMs = 10000,
    start = function(ctx) ctx.wakeQ = T.ask(ctx, "wake", {}) return T.judgeWake(ctx) end,   -- (single player: answered now)
    check = function(ctx) return T.judgeWake(ctx) end,
    onTimeout = function() return "no answer from the server" end }

Steps[#Steps + 1] = { id = "test NPCs", required = true, start = function(ctx)
    local list = T.subjects(ctx.player)
    if #list == 0 then
        return "FAIL", "no NPCs within " .. T.radius .. " tiles whose AI runs on this machine - stand near some (friendly is best)"
    end
    ctx.a, ctx.b = list[1], list[2]
    local uids, names = {}, {}
    for n = 1, math.min(3, #list) do uids[#uids + 1] = list[n].uid names[#names + 1] = nameOf(list[n].record) .. " (" .. list[n].uid .. ")" end
    T.send(ctx.player, "selftest_snapshot", { uids = uids, fresh = true })
    ctx.touched, ctx.before = true, {}
    for _, uid in ipairs(uids) do ctx.before[uid] = T.fieldsOf(uid) end
    return "PASS", #list .. " nearby; testing " .. table.concat(names, ", ")
end }

local function nearbyResidents(ctx)
    local R, out = J.Residents, {}
    for _, s in ipairs(T.subjects(ctx.player)) do
        local res = R and R.residentOf(s.record)
        if res ~= nil and R.isMember(res.baseId, ctx.player) then out[#out + 1] = s end
    end
    return out
end

-- Your own residents are never hostile to you (0.3.0 let a "provoked" mark win: they shot their base's players).
Steps[#Steps + 1] = { id = "residents friendly (here)", needs = "residents", start = function(ctx)
    local relations = ProjectALife and ProjectALife.Relations
    local list = nearbyResidents(ctx)
    if #list == 0 then return "SKIP", "none of your residents nearby" end
    local bad = {}
    for _, s in ipairs(list) do
        local okH, hostile = pcall(relations.hostileToPlayer, T.read(s.uid), ctx.player)
        local okS, stance = pcall(relations.playerStance, T.read(s.uid), ctx.player)
        if (okH and hostile == true) or (okS and stance == "hostile") then bad[#bad + 1] = nameOf(s.record) end
    end
    if #bad > 0 then return "FAIL", "hostile to you: " .. table.concat(bad, ", ") end
    return "PASS", #list .. " of your residents, none hostile"
end }

Steps[#Steps + 1] = asking("residents friendly (server)", "hostile", function(ctx)
    local uids = {}
    for _, s in ipairs(nearbyResidents(ctx)) do uids[#uids + 1] = s.uid end
    ctx.residentCount = #uids
    return { uids = uids }
end, function(ctx, result)
    if (ctx.residentCount or 0) == 0 then return "SKIP", "none of your residents nearby" end
    local bad = {}
    for _, r in ipairs(type(result) == "table" and result or {}) do if r.hostile and r.member then bad[#bad + 1] = r.uid end end
    if #bad > 0 then return "FAIL", "the server says hostile: " .. table.concat(bad, ", ") end
    return "PASS", "the server agrees: none hostile"
end, { needs = "residents" })

-- The relay carries nothing in memory.admin any more (0.7.2): A-Life takes any admin table for an admin spawn, so a
-- resident or ordered NPC with the old entry (memory.admin.jimmy) dropped out of its census. The server strips them a game
-- minute after it starts (Relay.lua R.cleanupAdmin); every record this machine knows should be clean after that.
Steps[#Steps + 1] = { id = "no admin mark (relay)", start = function(ctx)
    local reg, RL = actors(), J.Relay
    if type(reg) ~= "table" or type(reg.records) ~= "table" or RL == nil then return "SKIP", "no A-Life registry here" end
    local seen, old = 0, {}
    for _, record in pairs(reg.records) do
        if type(record) == "table" then
            seen = seen + 1
            if RL.leftover(record.memory) and #old < 8 then old[#old + 1] = nameOf(record) end
        end
    end
    if seen == 0 then return "SKIP", "no NPCs known here" end
    if #old > 0 then
        return "FAIL", "still carry the old relay entry (memory.admin.jimmy, an admin-spawn mark to A-Life): " .. table.concat(old, ", ")
            .. " (the server removes it a game minute after it starts)"
    end
    return "PASS", seen .. " NPCs known here, none with the old relay entry"
end }

-- Recruits keep their look and gear (0.4.1): their profile copy is frozen to what they wore, and survives the Creator's
-- save in the real game; old copies in the workman default are rebuilt; a weapon going into a store keeps its condition.
Steps[#Steps + 1] = asking("residents keep their look (server)", "gear", nil, function(ctx, result)
    if type(result) ~= "table" or result.unavailable then return "SKIP", "no profile copies here (A-Life's Creator store isn't loaded)" end
    local list = type(result.list) == "table" and result.list or {}
    if #list == 0 then return "SKIP", "you have no residents" end
    local broken, old, kept, frozen, armed = {}, {}, {}, 0, 0
    for _, r in ipairs(list) do
        if r.roundTrip == false then broken[#broken + 1] = tostring(r.name) .. " (" .. tostring(r.was) .. " -> " .. tostring(r.now) .. ")" end
        if r.adopted and r.untouched and not r.frozen then old[#old + 1] = tostring(r.name) end
        if r.adopted and r.workman and not r.untouched and not r.frozen then kept[#kept + 1] = tostring(r.name) end
        if r.frozen then frozen = frozen + 1 end
        if r.armed then armed = armed + 1 end
    end
    if #broken > 0 then return "FAIL", "a frozen copy wouldn't come through the Creator's save the same: " .. table.concat(broken, "; ") end
    local notes = {}
    if #old > 0 then notes[#notes + 1] = "still in the workman default (the rebuild runs every game minute): " .. table.concat(old, ", ") end
    if #kept > 0 then
        notes[#notes + 1] = "saved in the Creator but still in the workman outfit (left as they are; restyle them there): " .. table.concat(kept, ", ")
    end
    if result.createItem ~= nil and result.createItem ~= 3 then
        notes[#notes + 1] = "A-Life rebuilt a condition-3 pistol as condition " .. tostring(result.createItem) .. " (weapons going into a store)"
    end
    local summary = string.format("%d residents: %d frozen copies, the Creator's save keeps what they wear; %d armed", #list, frozen, armed)
    if #notes > 0 then return "WARN", summary .. "; " .. table.concat(notes, "; ") end
    return "PASS", summary
end, { needs = "residents" })

-- A-Life 1.3.14 bars guns for NPCs whose profile lists none (Weapons.firearmsAllowed reads the stamp its hydrator puts on
-- the shell as they spawn, from the plan): every resident nearby, and anyone carrying a gun we gave them, must be allowed.
Steps[#Steps + 1] = { id = "guns usable", start = function(ctx)
    local weapons = ProjectALife and ProjectALife.Weapons
    if weapons == nil or type(weapons.firearmsAllowed) ~= "function" then return "SKIP", "this A-Life doesn't bar guns (before 1.3.14)" end
    local R, checked, barred = J.Residents, 0, {}
    for _, s in ipairs(T.subjects(ctx.player)) do
        local memory = type(s.record) == "table" and type(s.record.memory) == "table" and s.record.memory or {}
        local gun = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon.pending ~= true and J.isFirearmType(memory.jimmyWeapon.fullType) ~= false
        local resident = R ~= nil and J.enabled("residents") and R.residentOf(s.record) ~= nil
        if resident or gun then   -- (a gun we gave is allowed with ArmedGuards off too: it's in their saved weapons)
            checked = checked + 1
            local ok, allowed = pcall(weapons.firearmsAllowed, s.shell)
            if not ok or allowed ~= true then barred[#barred + 1] = nameOf(s.record) end
        end
    end
    if checked == 0 then return "SKIP", "no residents, or NPCs carrying a gun we gave them, nearby" end
    if #barred > 0 then
        return "FAIL", "barred from guns: " .. table.concat(barred, ", ") .. " (anyone on screen since before this version is stamped at their next spawn)"
    end
    return "PASS", checked .. " residents or NPCs we armed nearby, all allowed guns"
end }

-- The kit report (Residents/Kit.lua, docs/schedule.md S12b): a resident's record carries what's on their body - the weapon
-- in hand, the rounds in it and the spare ones - for the faction window's person panel. Only the game shows it: the body's
-- modData, A-Life's magazine count, and in multiplayer the client's report reaching the server (Relay.clientKeys).
local function kitText(k)
    if type(k) ~= "table" then return "nothing" end
    if k.inf then return string.format("%s, never runs out", tostring(k.hand or "empty hands")) end
    if k.loaded == nil then return string.format("%s (no rounds in it), %s spare", tostring(k.hand or "empty hands"), tostring(k.reserve or "?")) end
    return string.format("%s %s + %s", tostring(k.hand), tostring(k.loaded), tostring(k.reserve or "?"))
end
local function kitHere(ctx)
    local K = J.Residents and J.Residents.kit
    if K == nil then return "FAIL", "Residents/Kit.lua isn't loaded" end
    local list = nearbyResidents(ctx)
    if #list == 0 then return "SKIP", "none of your residents nearby" end
    local good, bad = {}, {}
    for _, s in ipairs(list) do
        local body = K.read(s.shell)
        local record = T.read(s.uid)
        local stored = record and type(record.memory) == "table" and record.memory.jimmyKit or nil
        -- (slung: the weapon isn't in the hand just now - a sip, a smoke, a bandage - and A-Life's active weapon was read)
        local _, inHand = J.call(s.shell, "getPrimaryHandItem")
        local slung = body ~= nil and body.hand ~= nil and K.weapon(s.shell) ~= inHand
        if type(stored) == "table" and K.same(stored, body) then good[#good + 1] = nameOf(s.record) .. ": " .. kitText(stored) .. (slung and " (slung)" or "")
        else bad[#bad + 1] = string.format("%s: the record says %s, the body %s", nameOf(s.record), kitText(stored), kitText(body)) end
    end
    if #bad > 0 then return nil, table.concat(bad, "; ") end
    local detail = #list .. " of your residents report what's on them (" .. table.concat(good, "; ") .. ")"
    local weapons = ProjectALife and ProjectALife.Weapons
    if weapons == nil or type(weapons.current) ~= "function" then
        return "WARN", detail .. "; A-Life's Weapons.current is missing here: a weapon slung for a sip or a bandage reads as empty hands"
    end
    return "PASS", detail
end
Steps[#Steps + 1] = { id = "residents kit (here)", needs = "residents", timeoutMs = 45000,
    start = function(ctx) local status, detail = kitHere(ctx) if status then return status, detail end end,
    check = function(ctx) local status, detail = kitHere(ctx) ctx.kitWhy = detail if status then return status, detail end end,
    onTimeout = function(ctx) return "a report is a change behind after 45 s (one is written at most every 30 s): " .. tostring(ctx.kitWhy) end }

Steps[#Steps + 1] = asking("residents kit (server)", "kit", function(ctx)
    local uids = {}
    for _, s in ipairs(nearbyResidents(ctx)) do uids[#uids + 1] = s.uid end
    ctx.kitCount = #uids
    return { uids = uids }
end, function(ctx, result)
    if (ctx.kitCount or 0) == 0 then return "SKIP", "none of your residents nearby" end
    local live, other = {}, {}
    for _, r in ipairs(type(result) == "table" and result or {}) do
        local text = string.format("%s: %s (%s%s)", tostring(r.name), kitText(r), tostring(r.src or "nothing"),
            r.ageMin and (", " .. tostring(r.ageMin) .. " game min old") or "")
        if r.src == "live" then live[#live + 1] = text else other[#other + 1] = text end
    end
    if #other > 0 then
        return "WARN", "the faction window would show these from what A-Life saved, not from their machine's report: " .. table.concat(other, "; ")
            .. (#live > 0 and ("; live: " .. table.concat(live, "; ")) or "")
    end
    if #live == 0 then return "FAIL", "the server answered for nobody" end
    return "PASS", "the server has " .. #live .. " live reports (" .. table.concat(live, "; ") .. ")"
end, { needs = "residents" })

-- The base card's food and ammo (FactionPage.lua P.food / P.ammo, S12a): the stores counted by calibre with the game's
-- real items (a box's rounds, a mod's round with its own ammo type), the rounds on people, the Food store's count; with
-- every container in Quarters on, how many quarters tiles hold a container.
Steps[#Steps + 1] = asking("base food and ammo (server)", "stock", nil, function(ctx, result)
    local list = type(result) == "table" and result or {}
    if #list == 0 then return "SKIP", "you manage no base" end
    local parts, uncounted = {}, {}
    for _, b in ipairs(list) do
        local rows = {}
        for _, a in ipairs(type(b.ammo) == "table" and b.ammo or {}) do
            rows[#rows + 1] = string.format("%s %s in stores, %s on people, %s gun(s)", tostring(a.name or a.t), a.stores ~= nil and tostring(a.stores) or "?",
                tostring(a.held), tostring(a.guns))
            if a.stores == nil then uncounted[b.name] = true end
        end
        local food = type(b.food) == "table" and b.food or {}
        local quarters = b.quarters and string.format(" (every container in Quarters on: %s tile(s) with one)", tostring(b.quartersTiles or 0)) or ""
        parts[#parts + 1] = string.format("%s: %s Ammo/Weapons store tile(s)%s%s; %s; other rounds %s; %s supplies%s, Food store %s", tostring(b.name),
            tostring(b.ammoStores), quarters, b.ageH and string.format(", counted %.1f h ago", b.ageH) or "",
            #rows > 0 and table.concat(rows, " | ") or "no gun that takes rounds", b.otherRounds ~= nil and tostring(b.otherRounds) or "?",
            tostring(food.supplies), food.days and string.format(" (%.1f days)", food.days) or "",
            food.items ~= nil and (tostring(food.items) .. " item(s)") or (food.stores == 0 and "none" or "not counted"))
    end
    local names = {}
    for name in pairs(uncounted) do names[#names + 1] = tostring(name) end
    table.sort(names)
    if #names > 0 then
        return "WARN", "a store not counted by calibre yet (stand near it, it is counted every 10 game minutes) at " .. table.concat(names, ", ")
            .. ": " .. table.concat(parts, " || ")
    end
    return "PASS", table.concat(parts, " || ")
end, { needs = "residents" })

-- The faction window with this game's fonts (FactionWindow.lua W.fit, S13b): its size on this screen and on the game's
-- smallest one (1280 x 720), the People section's search box, selects, list and person sheet inside it and none over
-- another, the sheet's portrait column and TODAY tiles fitting; the Schedule section's top row, banner, grid and foot
-- inside it and none over another, the grid with 6 rows or more; the Bases section's base list, tabs, toolbar, plan and parts
-- inside it and its Overview's tiles whole; the window at its smallest with nothing wrong either; the Missions section's cards, Who goes / Every day / Send and its lower list inside it;
-- the Reputation section's search, table, admin bar and Reset inside it; the News section's kind buttons and feed inside it.
-- Only the game knows its font heights and text widths (the font size option scales them).
Steps[#Steps + 1] = { id = "faction window fits (here)", needs = "residents", start = function()
    local W = J.FactionWindow
    if W == nil or type(W.fit) ~= "function" then return "SKIP", "no faction window on this machine" end
    if type(getCore) ~= "function" or type(getTextManager) ~= "function" then return "SKIP", "no screen here" end
    local core = getCore()
    local screenW, screenH = core:getScreenWidth(), core:getScreenHeight()
    local parts, bad = {}, {}
    for _, screen in ipairs({ { screenW, screenH, "this screen" }, { 1280, 720, "the smallest screen" } }) do
        local ok, fit = pcall(W.fit, screen[1], screen[2], W.report)
        if not ok then return "FAIL", "the layout failed for " .. screen[3] .. ": " .. tostring(fit) end
        parts[#parts + 1] = string.format("%s %dx%d: window %dx%d (side menu %d, content %d; at least %dx%d), the person sheet gets %d of the %d px it wants (portrait %dx%d), the list shows %d people",
            screen[3], screen[1], screen[2], fit.winW or fit.w, fit.h, fit.navW or 0, fit.w, fit.minW or 0, fit.minH or 0, fit.sheetH or 0, fit.sheetWants or 0, fit.portraitW or 0,
            fit.portraitH or 0, fit.listRows or 0)
        if fit.minProblems ~= nil and #fit.minProblems > 0 then bad[#bad + 1] = screen[3] .. " at its smallest: " .. table.concat(fit.minProblems, ", ") end
        if fit.gridRows ~= nil then   -- (the Schedule section, S15a; its design's look, UI rework milestone 2)
            parts[#parts + 1] = string.format("the schedule grid shows %d of the %d rows the biggest base needs%s, a shift column is %d px%s%s",
                fit.gridRows, fit.gridRowsNeeded or 0, fit.gridCompact == true and " (compact rows at this font)" or "", fit.gridShiftW or 0,
                fit.gridCellFits == false and " (a Work cell's text is cut at this font)" or "",
                fit.gridTopFits == false and " (Shifts by takes its short title at this font)" or "")
        end
        if fit.basesPlan ~= nil then   -- (the Bases section: the base manager inside My people)
            parts[#parts + 1] = string.format("Bases: plan %d px, the parts list shows %d rows, the toolbar on %d row(s)%s", fit.basesPlan, fit.basesPartRows or 0,
                fit.basesToolRows or 1, fit.basesShort == true and " (short labels at this font)" or "")
        end
        if fit.basesRows ~= nil then   -- (its Overview: the tiles on a row, the calibre rows under the stores)
            parts[#parts + 1] = string.format("the Bases Overview shows %d tile(s) a row and %d calibre row(s) without scrolling%s", fit.basesTilesPer or 0, fit.basesRows,
                fit.basesCompact == true and " (compact at this font)" or "")
        end
        if fit.missionsRows ~= nil then   -- (Missions, UI rework milestone 2: the kind cards on a row, the lower list's rows)
            parts[#parts + 1] = string.format("Missions shows %d kind card(s) a row and %d row(s) of every day / recent%s", fit.missionsKindsPer or 0,
                fit.missionsRows, fit.missionsCompact == true and " (compact at this font)" or "")
        end
        if fit.repRows ~= nil then   -- (Reputation, UI rework milestone 2: the table's rows with the admin bar and Reset shown)
            parts[#parts + 1] = string.format("Reputation shows %d faction row(s)%s", fit.repRows, fit.repCompact == true and " (compact at this font)" or "")
        end
        if fit.newsRows ~= nil then   -- (News, UI rework milestone 2: one-line items the feed shows under the kind buttons)
            parts[#parts + 1] = string.format("News shows %d item(s)%s", fit.newsRows, fit.newsCompact == true and " (compact at this font)" or "")
        end
        if fit.homeRows ~= nil then   -- (Home, UI rework: what the attention box and the news get at this font)
            parts[#parts + 1] = string.format("Home shows %d attention line(s) and %d news line(s)", fit.homeRows, fit.homeNews or 0)
        end
        if (fit.winW or fit.w) > screen[1] or fit.h > screen[2] then bad[#bad + 1] = screen[3] .. ": the window is bigger than the screen" end
        if #fit.problems > 0 then bad[#bad + 1] = screen[3] .. ": " .. table.concat(fit.problems, ", ") end
    end
    local detail = string.format("font heights %d / %d / %d; ", getTextManager():getFontHeight(UIFont.Small), getTextManager():getFontHeight(UIFont.Medium),
        getTextManager():getFontHeight(UIFont.Large)) .. table.concat(parts, "; ")
    if #bad > 0 then return "FAIL", table.concat(bad, "; ") .. " (" .. detail .. ")" end
    return "PASS", detail .. " (a sheet that gets less than it wants scrolls)"
end }

-- The Bases section with this game's fonts (BaseAreas/ManagerLayout.lua L.fit), in the room My people gives it
-- (FactionWindow W.plan: the content area at the size it opens at and at its smallest) on this screen and on the smallest
-- one (1280 x 720): the base list, the tabs, the toolbar, the plan and the PARTS list inside it and none over another, the
-- plan big enough to read and the parts list with 4 rows or more. Only the game knows its font heights and text widths.
Steps[#Steps + 1] = { id = "base manager fits (here)", start = function()
    local M, W = J.BaseManager, J.FactionWindow
    if M == nil or type(M.fit) ~= "function" then return "SKIP", "no Bases section on this machine" end
    if W == nil or type(W.plan) ~= "function" then return "SKIP", "no My people window to hold it" end
    if type(getCore) ~= "function" or type(getTextManager) ~= "function" then return "SKIP", "no screen here" end
    local core = getCore()
    local parts, bad = {}, {}
    for _, screen in ipairs({ { core:getScreenWidth(), core:getScreenHeight(), "this screen" }, { 1280, 720, "the smallest screen" } }) do
        local okP, plan = pcall(W.plan, screen[1], screen[2], W.report)
        if not okP then return "FAIL", "My people's size failed for " .. screen[3] .. ": " .. tostring(plan) end
        for _, size in ipairs({ { plan.w, plan.h - plan.m.chrome, "as it opens" }, { plan.minW - plan.navW, plan.minH - plan.m.chrome, "at its smallest" } }) do
            local ok, fit = pcall(M.fit, size[1], size[2])
            if not ok then return "FAIL", "the layout failed for " .. screen[3] .. " " .. size[3] .. ": " .. tostring(fit) end
            parts[#parts + 1] = string.format("%s %dx%d %s: section %dx%d, plan %d px, the parts list shows %d rows, stores %d a line, the toolbar on %d row(s)%s%s",
                screen[3], screen[1], screen[2], size[3], fit.w, fit.h, fit.plan, fit.partRows, fit.per, fit.toolRows or 1,
                fit.compact and " (short labels at this font)" or "", fit.legend and "" or " (no legend at this font)")
            if #fit.problems > 0 then bad[#bad + 1] = screen[3] .. " " .. size[3] .. ": " .. table.concat(fit.problems, ", ") end
        end
    end
    local detail = table.concat(parts, "; ")
    if #bad > 0 then return "FAIL", table.concat(bad, "; ") .. " (" .. detail .. ")" end
    return "PASS", detail
end }

Steps[#Steps + 1] = asking("standing", "standing", function(ctx) return { uid = ctx.a.uid } end, function(ctx, result)
    if type(result) ~= "table" or result.faction == nil then return "SKIP", "no standing for this NPC" end
    local relations = ProjectALife and ProjectALife.Relations
    local okS, stance = pcall(relations.playerStance, T.read(ctx.a.uid), ctx.player)
    return "PASS", "with " .. tostring(result.faction) .. ": " .. tostring(result.label) .. " (A-Life shows " .. tostring(okS and stance or "?") .. ")"
end, { needs = "standing" })

Steps[#Steps + 1] = asking("beds", "beds", nil, function(ctx, result)
    local list = type(result) == "table" and result or {}
    if #list == 0 then return "SKIP", "you have no base" end
    local parts, zero = {}, false
    for _, b in ipairs(list) do
        local counted = b.counted == nil and "not loaded" or tostring(b.counted)
        parts[#parts + 1] = b.name .. ": " .. b.quarters .. " quarters, beds " .. counted .. " (stored " .. tostring(b.stored) .. "), room for " .. tostring(b.capacity)
            .. (b.override and (", admin set " .. tostring(b.override) .. " beds") or "")
        if b.quarters > 0 and b.counted == 0 and not b.override then zero = true end
    end
    return zero and "WARN" or "PASS", table.concat(parts, " | ") .. (zero and " - loaded quarters with no beds: check the server log's 'no beds found' line" or "")
end, { needs = "residents" })

-- Every hover-tag line builds without an error for the test NPCs.
Steps[#Steps + 1] = { id = "hover tags", start = function(ctx)
    local errors, lines = {}, 0
    for _, s in ipairs({ ctx.a, ctx.b }) do
        for n, provider in ipairs(J.tagLines or {}) do
            local ok, line = pcall(provider, T.read(s.uid), ctx.player, s.shell)
            if not ok then errors[#errors + 1] = "line " .. n .. ": " .. tostring(line)
            elseif type(line) == "table" and type(line.text) == "string" then
                lines = lines + 1
                if string.find(line.text, "IGUI_ALJ_", 1, true) or string.find(line.text, "%$s") then errors[#errors + 1] = "raw text: " .. line.text end
            end
        end
        if ctx.b == nil then break end
    end
    if #errors > 0 then return "FAIL", table.concat(errors, "; ") end
    return "PASS", lines .. " tag lines, no errors"
end }

-- Whether A-Life will run one of our modules, for a module not called in the step's 10 s: A-Life's decision chain stops
-- at the first module with an answer (ModuleRegistry.evaluate), so a late one (keep distance, priority 42) isn't reached
-- while residents hold their posts (12) or sit out an idle beat (23 s): not being called in a 10 s window is no fault.
-- FAIL only when it isn't registered or no test NPC's profile allows it; PASS when it's allowed and A-Life has called it
-- this session; WARN when it's allowed but has never been called. Returns status, text.
function T.moduleVerdict(ctx, id)
    local reg = ProjectALife and ProjectALife.ModuleRegistry
    local m = reg and type(reg.modules) == "table" and reg.modules[id] or nil
    if m == nil then return "FAIL", id .. " isn't registered with A-Life" end
    local records, allowed = {}, false
    for _, s in ipairs({ ctx.a, ctx.b }) do
        local r = s and T.read(s.uid)
        if r then records[#records + 1] = r end
    end
    local answered = 0
    for _, r in ipairs(records) do
        if type(reg.allows) == "function" then
            local ok, yes = pcall(reg.allows, r, id)
            if ok then answered = answered + 1 end
            if ok and yes == true then allowed = true end
        end
    end
    if answered == 0 then allowed = true end   -- (nobody to ask, or A-Life couldn't say: registered is all it can tell)
    if not allowed then return "FAIL", id .. " isn't allowed for " .. #records .. " test NPC(s) (not in their profile, or switched off)" end
    local calls = J.moduleCalls[id] or 0
    if calls > 0 then
        return "PASS", string.format("%s reachable (priority %s), not reached in 10 s (earlier modules or idle beats held every nearby NPC); called %d time(s) this session",
            id, tostring(m.priority), calls)
    end
    return "WARN", id .. " is allowed (priority " .. tostring(m.priority) .. ") but A-Life hasn't called it once this session"
end

Steps[#Steps + 1] = { id = "modules run", timeoutMs = 10000,
    start = function(ctx)
        ctx.calls = {}
        for _, id in ipairs(J.moduleIds or {}) do ctx.calls[id] = J.moduleCalls[id] or 0 end
        if #(J.moduleIds or {}) == 0 then return "SKIP", "no modules registered" end
    end,
    check = function(ctx)
        for _, id in ipairs(J.moduleIds) do if (J.moduleCalls[id] or 0) <= ctx.calls[id] then return nil end end
        return "PASS", "A-Life called every one of our modules"
    end,
    -- (at 10 s: the modules not called in the window are judged by T.moduleVerdict, not failed for it)
    report = function(ctx)
        local worst, rank, called, notes = "PASS", { PASS = 1, WARN = 2, FAIL = 3 }, 0, {}
        for _, id in ipairs(J.moduleIds) do
            if (J.moduleCalls[id] or 0) > ctx.calls[id] then called = called + 1
            else
                local st, text = T.moduleVerdict(ctx, id)
                if rank[st] > rank[worst] then worst = st end
                notes[#notes + 1] = text
            end
        end
        return worst, called .. " of " .. #J.moduleIds .. " modules called in 10 s" .. (#notes > 0 and ("; " .. table.concat(notes, "; ")) or "")
    end }

-- What nearby residents actually do for 10 s (A-Life's intent each moment): shows anything holding them
-- (an old hold order shows as hold_position) or keeping them from their own routine.
Steps[#Steps + 1] = { id = "residents' routine", needs = "residents", timeoutMs = 10000,
    start = function(ctx)
        local R = J.Residents
        ctx.routine = {}
        for _, s in ipairs(T.subjects(ctx.player)) do
            if R and R.residentOf(s.record) ~= nil and #ctx.routine < 6 then ctx.routine[#ctx.routine + 1] = { uid = s.uid, name = nameOf(s.record), seen = {} } end
        end
        if #ctx.routine == 0 then return "SKIP", "no residents nearby" end
    end,
    check = function() return nil end,
    onTimeout = function(ctx) return nil end,
    sample = function(ctx)
        local decisions = ProjectALife and ProjectALife.DecisionLoop
        local states = decisions and type(decisions.states) == "table" and decisions.states or {}
        local orders = decisions and type(decisions.orders) == "table" and decisions.orders or {}
        for _, r in ipairs(ctx.routine) do
            local st = states[r.uid]
            local what = type(st) == "table" and (tostring(st.kind) .. "/" .. tostring(st.intent)) or "none"
            r.seen[what] = (r.seen[what] or 0) + 1
            if type(orders[r.uid]) == "table" then r.order = tostring(orders[r.uid].kind) .. " (" .. tostring(orders[r.uid].source) .. ")" end
        end
    end,
    report = function(ctx)
        local parts, held = {}, false
        for _, r in ipairs(ctx.routine) do
            local seen = {}
            for what, n in pairs(r.seen) do
                seen[#seen + 1] = what .. " x" .. n
                if string.find(what, "hold_position", 1, true) then held = true end
            end
            table.sort(seen)
            parts[#parts + 1] = r.name .. ": " .. table.concat(seen, ", ") .. (r.order and ("; order " .. r.order) or "")
        end
        return held and "WARN" or "PASS", table.concat(parts, " | ")
    end }

Steps[#Steps + 1] = { id = "wound recorded", needs = "injuries", skipIf = T.ourWoundsStandDown, timeoutMs = 10000,
    start = function(ctx)
        ctx.aPart = T.freePart(ctx.a.uid, "leg_l")
        T.send(ctx.player, "npcInjured", { uid = ctx.a.uid, part = ctx.aPart, kind = "deep", severity = 35 })
    end,
    check = function(ctx)
        if T.woundOn(ctx.a.uid, ctx.aPart, "deep") then return "PASS", "deep wound (" .. ctx.aPart .. ") on " .. nameOf(ctx.a.record) end
    end,
    onTimeout = function() return "the wound never reached this machine's copy of the record (server flush or MP relay)" end }

Steps[#Steps + 1] = { id = "wound effects", needs = "injuries", skipIf = T.ourWoundsStandDown, timeoutMs = 6000,
    check = function(ctx)
        local _, data = J.call(ctx.a.shell, "getModData")
        -- ours, or A-Life's own count when it already had wounds (then ours isn't needed)
        if type(data) ~= "table" or (data.jimmyWounds ~= true and (tonumber(data.ProjectALifeWounds) or 0) == 0) then return nil end
        local inj = J.Injuries
        local tag = inj and inj.tagLine(T.read(ctx.a.uid))
        local limp = data.jimmyLimp == true and "limping" or "not limping"
        if tag == nil then return "WARN", "bleeding marker set, " .. limp .. ", but no hover tag line" end
        return "PASS", "bleeding marker set, " .. limp .. ", tag: " .. tostring(tag.text)
    end,
    onTimeout = function() return "no bleeding marker on the NPC (Inj.apply isn't running here?)" end }

-- Medical Check opens on the wounded NPC (and closes again).
Steps[#Steps + 1] = { id = "Medical Check window", needs = "injuries", start = function(ctx)
    local med = J.Injuries and J.Injuries.medical
    if med == nil or type(med.open) ~= "function" or ISCollapsableWindow == nil then return "SKIP", "no game UI here" end
    local patient = { uid = ctx.a.uid, name = nameOf(ctx.a.record), shell = ctx.a.shell, record = T.read(ctx.a.uid) }
    local ok, window = pcall(med.open, ctx.player, patient)
    if not ok then return "FAIL", "opening it failed: " .. tostring(window) end
    local okR, err = pcall(med.refresh)
    pcall(function() window:removeFromUIManager() end)
    med.window = nil
    if not okR then return "FAIL", "it opened but failed to fill in: " .. tostring(err) end
    return "PASS", "opened on " .. patient.name .. " and closed"
end }

Steps[#Steps + 1] = { id = "self-care", needs = "injuries", skipIf = T.ourWoundsStandDown, timeoutMs = 45000,
    start = function(ctx)
        local inj = J.Injuries
        ctx.selfBefore = inj and inj.metrics.selfBandaged or 0
        ctx.aHasDressing = inj and inj.dressingIn(ctx.a.shell) ~= nil
        if J.opt("Injuries_SelfCare", true) ~= true then return "SKIP", "Injuries_SelfCare is off" end
    end,
    check = function(ctx)
        local w = T.woundOn(ctx.a.uid, ctx.aPart, "deep")
        if w == nil or not w.bandaged then return nil end
        local inj = J.Injuries
        local by = (inj.metrics.selfBandaged or 0) > ctx.selfBefore and "by themselves" or "by a groupmate or A-Life's own healing"
        return "PASS", "wound bandaged " .. by
    end,
    onTimeout = function(ctx)
        return "not bandaged within 45 s (" .. (ctx.aHasDressing and "had a dressing at the start" or "no dressing at the start")
            .. "); " .. T.explain(ctx.a.uid, ctx.a.shell)
    end }

-- The dressings (Injuries' list) an NPC carries, taken out of their inventory for a step and given back by
-- T.giveBackDressings (at the step's end, and again by the undo step). Returns the item types taken.
T.maxDressings = 20
function T.takeDressings(ctx, uid, shell)
    local inj, taken = J.Injuries, {}
    if inj == nil or shell == nil then return taken end
    for _ = 1, T.maxDressings do
        local item, fullType = inj.dressingIn(shell)
        if item == nil then break end
        local _, container = J.call(item, "getContainer")
        if not J.call(container, "DoRemoveItem", item) then break end
        taken[#taken + 1] = fullType
    end
    if #taken > 0 then
        ctx.dressingsTaken = ctx.dressingsTaken or {}
        ctx.dressingsTaken[#ctx.dressingsTaken + 1] = { uid = uid, shell = shell, types = taken }
        ctx.touched = true
    end
    return taken
end

-- Put back what T.takeDressings took (into the main inventory; the shell on screen now, else the one it was taken
-- from). What can't go back yet stays listed for the next try. Returns how many went back.
function T.giveBackDressings(ctx)
    local n, left = 0, {}
    for _, e in ipairs(ctx.dressingsTaken or {}) do
        local _, inventory = J.call(T.shellOf(e.uid) or e.shell, "getInventory")
        local still = {}
        for _, t in ipairs(e.types) do
            local ok, item = J.call(inventory, "AddItem", t)
            if ok and item ~= nil then n = n + 1 else still[#still + 1] = t end
        end
        if #still > 0 then e.types = still left[#left + 1] = e end
    end
    ctx.dressingsTaken = #left > 0 and left or nil
    return n
end

-- A helper walks over to bandage a groupmate. The patient's own dressings are taken first (and given back after):
-- carrying one, he bandaged himself (jimmy_dress_wounds) before the helper was even sent, and the step WARNed.
local function medicDone(ctx, st, detail)
    T.giveBackDressings(ctx)
    return st, detail
end

Steps[#Steps + 1] = { id = "medic comes", needs = "injuries", skipIf = T.ourWoundsStandDown, timeoutMs = 75000,
    start = function(ctx)
        if ctx.b == nil then return "SKIP", "needs a second NPC nearby" end
        if J.opt("Injuries_SelfCare", true) ~= true then return "SKIP", "Injuries_SelfCare is off" end
        local inj = J.Injuries
        ctx.bTaken = #T.takeDressings(ctx, ctx.b.uid, ctx.b.shell)
        ctx.bSelfBefore = inj and inj.metrics.selfBandaged or 0
        ctx.bPart = T.freePart(ctx.b.uid, "arm_r")
        T.send(ctx.player, "npcInjured", { uid = ctx.b.uid, part = ctx.bPart, kind = "deep", severity = 35 })
    end,
    check = function(ctx, elapsed)
        local inj = J.Injuries
        local w = T.woundOn(ctx.b.uid, ctx.bPart, "deep")
        if w == nil then return nil end
        if ctx.helper == nil then
            local _, px = J.call(ctx.b.shell, "getX")
            local _, py = J.call(ctx.b.shell, "getY")
            local helper = tonumber(px) and inj.findHelper(ctx.b.uid, T.read(ctx.b.uid), px, py, J.aiUids()) or nil
            if helper == nil then return medicDone(ctx, "SKIP", "no groupmate of " .. nameOf(ctx.b.record) .. " with a bandage within " .. inj.care.helpRadius .. " tiles") end
            ctx.helper, ctx.tendedBefore = helper, inj.metrics.tended or 0
            inj.care.tending[helper.uid] = { patient = ctx.b.uid, shell = helper.shell, untilMs = J.nowMs() + math.max(inj.care.tendMs, 60000) }
            ctx.helperName = nameOf(helper.record)
        end
        if not w.bandaged then return nil end
        local took = (ctx.bTaken or 0) > 0 and ("; the patient's own " .. ctx.bTaken .. " dressing(s) were taken first and given back") or ""
        if (inj.metrics.tended or 0) > ctx.tendedBefore then return medicDone(ctx, "PASS", ctx.helperName .. " walked over and bandaged " .. nameOf(ctx.b.record) .. took) end
        return medicDone(ctx, "WARN", string.format("%s got bandaged, but not by %s (self-bandaged +%d, else A-Life's healing)%s", nameOf(ctx.b.record), ctx.helperName,
            (inj.metrics.selfBandaged or 0) - (ctx.bSelfBefore or 0), took))
    end,
    onTimeout = function(ctx)
        T.giveBackDressings(ctx)
        if ctx.helper == nil then return "the wound never reached this machine's copy of the record" end
        return ctx.helperName .. " was sent but " .. nameOf(ctx.b.record) .. " wasn't bandaged within 75 s; helper "
            .. T.explain(ctx.helper.uid, ctx.helper.shell) .. "; patient " .. T.explain(ctx.b.uid, ctx.b.shell)
    end }

Steps[#Steps + 1] = { id = "needs moodles", needs = "needs", timeoutMs = 10000,
    start = function(ctx)
        T.send(ctx.player, "selftest_set", { uid = ctx.a.uid, field = "jimmyNeeds",
            value = { hunger = 85, thirst = 65, fatigue = 72, stress = 78, drunk = 0, sickness = 0, lastHours = J.worldHours() } })
    end,
    check = function(ctx)
        local list = moodles(ctx.a.uid, ctx.a.shell)
        local N, n, want = J.Needs, 0, 0
        for _, kind in ipairs({ "hunger", "thirst", "fatigue", "stress" }) do if N.on(kind) then want = want + 1 end end
        for _, m in ipairs(list) do if m.icon == "Status_Hunger" or m.icon == "Status_Thirst" or m.icon == "Mood_Sleepy" or m.icon == "Mood_Stressed" then n = n + 1 end end
        if want == 0 then return "SKIP", "hunger, thirst, fatigue and stress moodles are all off" end
        if n < want then return nil end
        local line = J.Needs.lineFor(T.read(ctx.a.uid))
        local names = {}
        for _, m in ipairs(list) do names[#names + 1] = tostring(m.name) end
        if line == nil then return "WARN", "moodles " .. table.concat(names, ", ") .. " but no voice line picked" end
        return "PASS", "moodles " .. table.concat(names, ", ") .. "; would say a '" .. tostring(line) .. "' line"
    end,
    onTimeout = function(ctx)
        local names = {}
        for _, m in ipairs(moodles(ctx.a.uid, ctx.a.shell)) do names[#names + 1] = tostring(m.name) end
        return "expected the hungry, thirsty, tired and stressed moodles that are on; saw: " .. (#names > 0 and table.concat(names, ", ") or "none")
    end }

Steps[#Steps + 1] = { id = "grief is sad", needs = "needs", timeoutMs = 10000,
    start = function(ctx)
        if J.Needs and not J.Needs.on("grief") then return "SKIP", "Needs_Grief is off" end
        T.send(ctx.player, "selftest_set", { uid = ctx.a.uid, field = "jimmyGrief",
            value = { name = "Self-test", untilHours = J.worldHours() + 12 } })
    end,
    check = function(ctx)
        if has(moodles(ctx.a.uid, ctx.a.shell), function(m) return m.icon == "Mood_Sad" end) then return "PASS", "sad moodle shown" end
    end,
    onTimeout = function() return "no sad moodle" end }

Steps[#Steps + 1] = { id = "infection stages", needs = "zombie_bites", timeoutMs = 10000,
    start = function(ctx)
        -- 45 percent of the way to turning, with the turn 1100 game hours off (restored long before).
        local h = J.worldHours()
        T.send(ctx.player, "selftest_set", { uid = ctx.a.uid, field = "jimmyInfection", value = { atHours = h - 900, turnAtHours = h + 1100, test = true } })
    end,
    check = function(ctx)
        local Z = J.ZombieBites
        local record = T.read(ctx.a.uid)
        local stage = Z and Z.stage(Z.progress(Z.infection(record and record.memory)))
        if stage == nil then return nil end
        if Z.tagLine(record) == nil then return "WARN", "stage " .. stage[2] .. " but no Bitten tag" end
        return "PASS", "stage " .. stage[2] .. ", Bitten tag shown"
    end,
    onTimeout = function() return "infection never showed up on this machine's copy of the record" end }

Steps[#Steps + 1] = { id = "fall wounds", needs = "injuries", start = function()
    local inj = J.Injuries
    local bad = {}
    for floors = 1, 4 do
        local wounds, harm = inj.fallWounds(floors)
        if #wounds == 0 or type(harm) ~= "number" then bad[#bad + 1] = floors .. " floors: none" end
        for _, w in ipairs(wounds) do
            if inj.parts[w[1]] == nil or inj.kinds[w[2]] == nil then bad[#bad + 1] = floors .. " floors: " .. tostring(w[1]) .. "/" .. tostring(w[2]) end
        end
    end
    if #bad > 0 then return "FAIL", table.concat(bad, "; ") end
    return "PASS", "falls of 1-4 floors give leg wounds"
end }

Steps[#Steps + 1] = { id = "hazard watcher", needs = "injuries", skipIf = T.ourWoundsStandDown, timeoutMs = 3000,
    start = function(ctx)
        if J.opt("Injuries_Falls", true) ~= true and J.opt("Injuries_Burns", true) ~= true then return "SKIP", "falls and burns are off" end
        ctx.hazardAt = J.Injuries.hazards.nextMs
    end,
    check = function(ctx)
        if J.Injuries.hazards.nextMs ~= ctx.hazardAt then return "PASS", "watching for falls and fire" end
    end,
    onTimeout = function() return "the fall and fire watcher isn't ticking" end }

Steps[#Steps + 1] = { id = "zombie bite gap", needs = "zombie_bites", start = function()
    local horde = ProjectALife and ProjectALife.HordeRelations
    local settings = horde and type(horde.settings) == "table" and horde.settings or nil
    if settings == nil then return "SKIP", "A-Life's crowd settings aren't on this machine" end
    local want = math.floor(1000 * math.max(0.5, tonumber(J.opt("ZombieBites_BiteGap", 3.5)) or 3.5))
    if settings.damageCooldownMs ~= want then return "FAIL", "one bite every " .. tostring((settings.damageCooldownMs or 0) / 1000) .. " s; should be " .. want / 1000 end
    return "PASS", "one bite every " .. want / 1000 .. " s, up to " .. tostring(settings.maximumBiters) .. " zombies at once (A-Life's own)"
end }

-- Resting near NPCs: what the look round says for you right now, and that the calm window really works on this build
-- (inside it the game's own "zombies in view" reads 0 to Lua, and its real number again after): sleep and foraging next
-- to friendly NPCs rest on that. Then who the game has in your view (what panic at a friendly face is judged on) and
-- the jump-scare timer, each a FAIL when this build doesn't offer what they read. (A missing wrap shows in the "hooks"
-- step.) Run it standing by an NPC.
Steps[#Steps + 1] = { id = "resting near NPCs", needs = "rest_near_npcs", start = function(ctx)
    local R = J.RestNearNpcs
    local C = R and R.client
    if R == nil or C == nil then return "SKIP", "the player's side isn't loaded on this machine" end
    local hooks = 0
    for id in pairs(J.wrapped) do if string.sub(id, 1, 15) == "rest_near_npcs:" then hooks = hooks + 1 end end
    local text = R.describe(ctx.player)
    if not C.eventsAdded then return "FAIL", "the menu and player-update handlers were never added (" .. hooks .. " wraps in place); " .. text end
    if not C.windowReady(ctx.player) then
        return "FAIL", "the calm window can't be opened on this build (the Stats class has no method table to swap): sleep, the vehicle menu and foraging keep the game's own rules; " .. text
    end
    local visible = R.counters(ctx.player)
    local _, stats = J.call(ctx.player, "getStats")
    local inside = R.calmly(ctx.player, function()
        local _, n = J.call(stats, "getNumVisibleZombies")
        return n
    end)
    local after = R.counters(ctx.player)
    if inside ~= 0 or after ~= visible then
        return "FAIL", string.format("the calm window read %s inside (should be 0) and %s after (should be %d); %s", tostring(inside), tostring(after), visible, text)
    end
    if not J.has(ctx.player, "getSpottedList") then
        return "FAIL", "the game's list of who you have in view (IsoPlayer.getSpottedList) isn't on this build: panic at a friendly face is never put back; " .. text
    end
    if not J.has(ctx.player, "getTimeSinceLastStab") or not J.has(ctx.player, "setTimeSinceLastStab") then
        return "FAIL", "the game's jump-scare timer (IsoPlayer.get/setTimeSinceLastStab) isn't on this build: a friendly NPC stepping out beside you still plays the sound; " .. text
    end
    local m = R.metrics
    local tail = string.format("; %s%s; %s; %s; %d wraps in place; this session: %d sleeps let through, %d menus corrected, fast-forward kept %d times, search mode kept %d, panic put back %d, followers moved back %d",
        R.describeSightings(ctx.player), J.isMultiplayerClient() and " (multiplayer: the server puts panic back, counted there as rest_panic_server)" or "",
        C.describeScare(ctx.player), C.describeSpeed(), hooks, m.sleeps, m.menus + m.radials, m.speedKept, m.forage, m.panic, m.room)
    if visible == 0 then return "PASS", "the calm window opens (nothing in view to show it reading 0: run this standing by an NPC); " .. text .. tail end
    return "PASS", string.format("in the calm window the game's %d in view read 0, and %d again after; %s%s", visible, visible, text, tail)
end }

-- Door markers: a marked door is shut behind NPCs only when an NPC opened it, which only A-Life's toggleGroup /
-- settleLeaf hooks can tell; and the close asks the game whether a car is in the way (a real door here answers).
Steps[#Steps + 1] = { id = "door markers: shut behind", needs = "door_marks", start = function(ctx)
    local missing = {}
    for _, fn in ipairs({ "toggleGroup", "settleLeaf" }) do
        if J.wrapped["door_marks:ProjectALife.ObstacleTraversal." .. fn] == nil then missing[#missing + 1] = fn end
    end
    if #missing > 0 then
        return "FAIL", "A-Life's " .. table.concat(missing, " and ") .. " not hooked: marked doors NPCs open are never shut behind them"
    end
    if IsoDoor == nil or IsoDoor.isDoubleDoorObstructed == nil then
        return "FAIL", "IsoDoor.isDoubleDoorObstructed isn't there: a marked double door could be shut onto a car"
    end
    local _, px = J.call(ctx.player, "getX")
    local _, py = J.call(ctx.player, "getY")
    local _, pz = J.call(ctx.player, "getZ")
    if tonumber(px) == nil or tonumber(py) == nil then return "SKIP", "no position" end
    local okCell, cell = pcall(getCell)
    local cx, cy, z, door = math.floor(px), math.floor(py), J.floorOf(pz), nil
    for r = 0, 12 do
        for x = cx - r, cx + r do
            for y = cy - r, cy + r do
                if door == nil and math.max(math.abs(x - cx), math.abs(y - cy)) == r then
                    local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
                    local okS, specials = J.call(sq, "getSpecialObjects")
                    local _, n = J.call(specials, "size")
                    for i = 0, (okS and tonumber(n) or 0) - 1 do
                        local _, o = J.call(specials, "get", i)
                        if door == nil and J.isa(o, "IsoDoor") then door = o end
                    end
                end
            end
        end
        if door ~= nil then break end
    end
    if door == nil then return "PASS", "hooked (no door within 12 tiles to ask about cars)" end
    local okO, blocked = J.call(door, "isObstructed")
    if not okO then return "FAIL", "the nearest door's isObstructed doesn't answer: marked doors could be shut onto cars" end
    return "PASS", "hooked; the nearest door says obstructed " .. tostring(blocked)
end }

-- Our own animation nodes (Services/Acts.lua, media/AnimSets/zombie/bumped/jimmy_*.xml) load and hold: JimmyReadBook for
-- 2 s on the first test NPC stays in the bumped state with the bump unchanged (the fence wrap keeps it), and the game has
-- the node playing (a missing node would sit in bumped with nothing to play). The spike's test hold module keeps A-Life's
-- routines off them meanwhile. Whatever A-Life has them doing is cancelled first (a walk's pathfinding takes the body
-- straight back out of bumped), and a body still getting there has actsEnterMs to reach the bumped state before the 2 s
-- clock starts.
T.actsHoldMs = 2000
T.actsEnterMs = 1500
T.actsHoldMarginMs = 1500   -- the hold module's hold lasts enter + hold + this
Steps[#Steps + 1] = { id = "acts: nodes load", needs = "acts", timeoutMs = 6000,
    skipIf = function(ctx)
        if J.Acts == nil then return "Services/Acts isn't loaded" end
        if ctx.a == nil or ctx.a.shell == nil then return "no test NPC" end
        return nil
    end,
    start = function(ctx)
        local s = ctx.a
        if J.ActsTest ~= nil then
            J.ActsTest.hold(s.uid, J.nowMs() + T.actsEnterMs + T.actsHoldMs + T.actsHoldMarginMs, s.shell)
        else
            J.Acts.cancelAction(s.uid, s.shell, "jimmy_selftest")
        end
        local ok, why = J.Acts.play(s.shell, "read", { uid = s.uid, test = "self-test" })
        if not ok then
            if J.ActsTest ~= nil then J.ActsTest.release(s.uid) end
            return "FAIL", "couldn't play JimmyReadBook on " .. nameOf(s.record) .. ": " .. tostring(why)
        end
        ctx.actsPlaying, ctx.actsSeen, ctx.actsInAt = true, nil, nil
    end,
    check = function(ctx, elapsed)
        local s = ctx.a
        local state, bump = J.Acts.read(s.shell)
        local f = J.Acts.fraction(s.shell, "JimmyReadBook")
        if f ~= nil then ctx.actsSeen = f end
        local live = J.Acts.current(s.shell) == "read"
        local held = state == "bumped" and bump == "JimmyReadBook" and live
        if held and ctx.actsInAt == nil then ctx.actsInAt = elapsed end
        if ctx.actsInAt == nil and live and elapsed < T.actsEnterMs then return nil end   -- (still getting into bumped)
        if held and elapsed - ctx.actsInAt < T.actsHoldMs then return nil end
        J.Acts.stop(s.shell, "self-test", { immediate = true })
        if J.ActsTest ~= nil then J.ActsTest.release(s.uid) end
        ctx.actsPlaying = false
        if not held then
            local e = J.Acts.ended[s.uid]
            local why = e and (" (" .. tostring(e.reason) .. ")") or ""
            if ctx.actsInAt == nil then
                return "FAIL", string.format("never entered bumped within %.1f s: state %s, bump '%s'%s", elapsed / 1000, state, bump, why)
            end
            return "FAIL", string.format("ended %.1f s into bumped: state %s, bump '%s'%s", (elapsed - ctx.actsInAt) / 1000, state, bump, why)
        end
        if ctx.actsSeen == nil then return "FAIL", "bumped with JimmyReadBook for 2 s, but the game had no such node playing (the XML didn't load?)" end
        return "PASS", string.format("JimmyReadBook held 2 s in the bumped state (the node playing, %.2f through its clip); fence kept it %d times",
            ctx.actsSeen, J.Acts.metrics.fenceKept or 0)
    end,
    onTimeout = function(ctx)
        if ctx.a ~= nil and ctx.actsPlaying then J.Acts.stop(ctx.a.shell, "self-test", { immediate = true }) end
        if ctx.a ~= nil and J.ActsTest ~= nil then J.ActsTest.release(ctx.a.uid) end
        return "timed out"
    end }

Steps[#Steps + 1] = { id = "undo", timeoutMs = 12000,
    start = function(ctx)
        T.giveBackDressings(ctx)   -- (a step stopped half-way still gives them back)
        T.send(ctx.player, "selftest_restore", {})
        ctx.touched = false
    end,
    check = function(ctx)
        for uid, before in pairs(ctx.before or {}) do
            if #T.fieldsDiffer(before, T.fieldsOf(uid)) > 0 then return nil end
        end
        return "PASS", "wounds, needs, grief and infection back as they were before the test"
    end,
    onTimeout = function(ctx)
        local out = {}
        for uid, before in pairs(ctx.before or {}) do
            local d = T.fieldsDiffer(before, T.fieldsOf(uid))
            if #d > 0 then out[#out + 1] = uid .. " (" .. table.concat(d, "; ") .. ")" end
        end
        return "not as before: " .. table.concat(out, " | ") .. " - use Debug > Self-test > Undo"
    end }

-- ---------------------------------------------------------------- running
-- A run is one step list (T.steps, the scenario's, the full test's). Optional step fields beyond the ones above:
--   section = "name" (the full test's stations): lines read "STATUS section/id - detail";
--   sectionRequired = true: a FAIL skips the rest of that section only ("undo" and always steps still run);
--   always = true: runs even after the run (or its section) was stopped;
--   skipIf(ctx) -> reason: SKIP with that reason; timeoutStatus = "WARN": what a timeout counts as (default FAIL).
-- Status "INFO" is counted apart (not in the done line). ctx.results holds every result with its time.
T.gapMs = 2000   -- a longer gap between ticks is a pause (or the game stalled): it doesn't count against the step

local function output(ctx, line)
    J.log((ctx.logPrefix or "self-test: ") .. line)
    ctx.lines[#ctx.lines + 1] = line
    if ctx.flush then
        ctx.sinceFlush = (ctx.sinceFlush or 0) + 1
        if ctx.sinceFlush >= 20 then ctx.sinceFlush = 0 T.writeFile(ctx.lines, ctx.fileName) end
    end
end

local function finish(step, ctx, status, detail)
    status = tostring(status)
    ctx.counts[status] = (ctx.counts[status] or 0) + 1
    local label = (step.section and (tostring(step.section) .. "/") or "") .. tostring(step.id)
    local changed = ctx.flush and step.section ~= ctx.lastSection
    ctx.lastSection = step.section
    output(ctx, status .. string.rep(" ", math.max(1, 5 - #status)) .. label .. " - " .. tostring(detail or ""))
    if ctx.results then
        ctx.results[#ctx.results + 1] = { section = step.section, id = step.id, status = status, detail = detail and tostring(detail) or "",
            ms = math.max(0, (ctx.now or 0) - (ctx.stepBegan or ctx.now or 0)) }
    end
    if status == "FAIL" and step.required then ctx.abort = true end
    if status == "FAIL" and step.sectionRequired and step.section and ctx.sectionFailed then ctx.sectionFailed[step.section] = step.id end
    if ctx.flush and (status == "FAIL" or changed) then ctx.sinceFlush = 0 T.writeFile(ctx.lines, ctx.fileName) end
end

-- A line that isn't a result (headings, what a station chose).
function T.info(ctx, text)
    output(ctx, "INFO  " .. tostring(text))
end

function T.writeFile(lines, fileName)
    if type(getFileWriter) ~= "function" then return false end
    local ok, writer = pcall(getFileWriter, fileName or T.fileName, true, false)
    if not ok or writer == nil then return false end
    for _, line in ipairs(lines) do pcall(function() writer:write(line .. "\n") end) end
    pcall(function() writer:close() end)
    return true
end

-- opts: steps, fileName, startedKey, doneKey (the scenario test uses these); the full test also passes
-- flush = true (rewrite the file as it goes), logPrefix, summary(ctx) -> lines (before the done line),
-- guard(ctx) -> reason (checked every tick: stops the run; kept as ctx.runGuard, since the steps use ctx.guard for the
-- guard resident's uid, which silenced the full test's upkeep every tick), ctx = { fields to start ctx with }.
function T.start(player, now, opts)
    if T.active ~= nil then note(player, "IGUI_ALJ_SelfTest_Busy") return false end
    now = now or J.nowMs()
    opts = type(opts) == "table" and opts or {}
    local ctx = { player = player, index = 0, lines = {}, counts = {}, nextMs = now, steps = opts.steps or Steps,
        fileName = opts.fileName or T.fileName, doneKey = opts.doneKey or "IGUI_ALJ_SelfTest_Done",
        logPrefix = opts.logPrefix, flush = opts.flush == true, summary = opts.summary, runGuard = opts.guard,
        sectionFailed = {}, results = {}, lastTick = now, now = now }
    for k, v in pairs(type(opts.ctx) == "table" and opts.ctx or {}) do ctx[k] = v end
    T.active = ctx
    output(ctx, "start - version " .. tostring(J.version) .. (J.isMultiplayerClient() and ", MP client" or ", single player"))
    note(player, opts.startedKey or "IGUI_ALJ_SelfTest_Started")
    T.advance(ctx, now)
    return true
end

local function skipWhy(ctx, step)
    local exempt = step.id == "undo" or step.always
    if ctx.abort and not exempt then return "stopped: " .. tostring(ctx.stopped or "a required step failed") end
    local stopped = step.section and ctx.sectionFailed and ctx.sectionFailed[step.section]
    if stopped and not exempt then return "station stopped: " .. tostring(stopped) .. " failed" end
    if step.needs and not J.enabled(step.needs) then return step.needs .. " is switched off" end
    if step.skipIf then
        local ok, why = pcall(step.skipIf, ctx)
        if ok and why ~= nil and why ~= false then return tostring(why) end
    end
    if step.id == "undo" and not ctx.touched then return "nothing was changed" end
    return nil
end

-- Move to the next step whose start doesn't finish it on the spot.
function T.advance(ctx, now)
    ctx.now = now
    while true do
        ctx.index = ctx.index + 1
        local step = (ctx.steps or Steps)[ctx.index]
        if step == nil then return T.done(ctx) end
        ctx.stepBegan = now
        local why = skipWhy(ctx, step)
        if why ~= nil then
            finish(step, ctx, "SKIP", why)
        else
            local ok, status, detail = pcall(step.start or function() end, ctx)
            if not ok then
                finish(step, ctx, "FAIL", "error: " .. tostring(status))
            elseif status ~= nil then
                finish(step, ctx, status, detail)
            elseif step.check == nil then
                finish(step, ctx, "PASS", "")
            else
                ctx.stepStart = now
                return
            end
        end
        if T.active ~= ctx then return end
    end
end

function T.paused()
    if type(isGamePaused) ~= "function" then return false end
    local ok, paused = pcall(isGamePaused)
    return ok and paused == true
end

function T.tick(now)
    local ctx = T.active
    if ctx == nil then return end
    now = now or J.nowMs()
    -- Step timeouts are real time: a pause (or a stall) doesn't count against the step waiting.
    local last = ctx.lastTick
    ctx.lastTick = now
    if last ~= nil and now > last then
        if T.paused() then
            ctx.stepStart = (ctx.stepStart or now) + (now - last)
            ctx.pausedMs = (ctx.pausedMs or 0) + (now - last)
            return
        elseif now - last > T.gapMs then
            local lost = now - last - T.tickMs
            ctx.stepStart = (ctx.stepStart or now) + lost
            ctx.pausedMs = (ctx.pausedMs or 0) + lost
        end
    end
    if now < ctx.nextMs then return end
    ctx.nextMs = now + T.tickMs
    ctx.now = now
    local step = (ctx.steps or Steps)[ctx.index]
    if step == nil then return T.done(ctx) end
    if ctx.runGuard and not ctx.stopped then
        local okG, why = pcall(ctx.runGuard, ctx)
        if okG and why ~= nil and why ~= false then T.stop(ctx.player, tostring(why)) end
    end
    if ctx.stopped and not (step.always or step.id == "undo") then
        finish(step, ctx, "SKIP", "stopped: " .. tostring(ctx.stopped))
        return T.advance(ctx, now)
    end
    if step.sample then pcall(step.sample, ctx) end
    if step.report and now - ctx.stepStart >= (step.timeoutMs or 10000) then
        local okR, st, why = pcall(step.report, ctx)
        finish(step, ctx, okR and st or "FAIL", okR and why or ("error: " .. tostring(st)))
        return T.advance(ctx, now)
    end
    local ok, status, detail = pcall(step.check, ctx, now - ctx.stepStart)
    if not ok then
        finish(step, ctx, "FAIL", "error: " .. tostring(status))
    elseif status ~= nil then
        finish(step, ctx, status, detail)
    elseif now - ctx.stepStart >= (step.timeoutMs or 10000) then
        local okT, why = pcall(step.onTimeout or function() return "timed out" end, ctx)
        finish(step, ctx, step.timeoutStatus or "FAIL", okT and why or "timed out")
    else
        return
    end
    T.advance(ctx, now)
end

-- Stop the run in progress: the step waiting ends as SKIP "stopped: <reason>", then only always steps
-- (tidying up) still run.
function T.stop(player, reason)
    local ctx = T.active
    if ctx == nil then return false end
    ctx.abort, ctx.stopped = true, tostring(reason or "stopped")
    return true
end

function T.done(ctx)
    if T.active ~= ctx then return end
    T.active = nil
    local c = ctx.counts
    if ctx.summary then
        local ok, lines = pcall(ctx.summary, ctx)
        if not ok then output(ctx, "summary failed: " .. tostring(lines))
        else for _, line in ipairs(type(lines) == "table" and lines or {}) do output(ctx, tostring(line)) end end
    end
    output(ctx, string.format("done - %d passed, %d failed, %d warnings, %d skipped", c.PASS or 0, c.FAIL or 0, c.WARN or 0, c.SKIP or 0))
    T.writeFile(ctx.lines, ctx.fileName)
    T.last = ctx
    note(ctx.player, ctx.doneKey or "IGUI_ALJ_SelfTest_Done", c.PASS or 0, c.FAIL or 0, c.WARN or 0, c.SKIP or 0)
end

T.nameOf, T.asking, T.explainOf = nameOf, asking, T.explain
T.note, T.output, T.finish, T.has, T.moodles = note, output, finish, has, moodles

-- ---------------------------------------------------------------- manual helpers
-- A few wounds on the NPC nearest to the admin, for trying Medical Check (spaced past the
-- server's double-report window). "Undo" puts the record back.
T.woundSet = { { "arm_l", "laceration", 40 }, { "torso", "bullet", 35 }, { "leg_r", "fracture", 45 }, { "head", "burn", 25 } }

function T.woundNearest(player, now)
    local target = T.subjects(player, 6)[1] or T.subjects(player)[1]
    if target == nil then note(player, "IGUI_ALJ_SelfTest_NoNpc") return false end
    T.send(player, "selftest_snapshot", { uids = { target.uid } })
    now = now or J.nowMs()
    for n, w in ipairs(T.woundSet) do
        T.queue[#T.queue + 1] = { at = now + n * 600, player = player,
            args = { uid = target.uid, part = w[1], kind = w[2], severity = w[3] } }
    end
    J.log("self-test: wounding " .. nameOf(target.record) .. " (" .. target.uid .. ") for Medical Check")
    note(player, "IGUI_ALJ_SelfTest_Wounded", nameOf(target.record))
    return true
end

function T.undo(player)
    T.send(player, "selftest_restore", {})
    note(player, "IGUI_ALJ_SelfTest_Undone")
end

function T.flushQueue(now)
    if #T.queue == 0 then return end
    local keep = {}
    for _, item in ipairs(T.queue) do
        if now >= item.at then T.send(item.player, "npcInjured", item.args) else keep[#keep + 1] = item end
    end
    T.queue = keep
end

-- One game tick: timed wounds, then the run. A tick that fails outright ends the run, but what it found so far
-- is still written to the file.
function T.onTick(now)
    pcall(T.flushQueue, now)
    local ok, err = pcall(T.tick, now)
    if not ok then
        J.log("self-test tick failed: " .. tostring(err))
        local ctx = T.active
        T.active = nil
        if ctx ~= nil then
            ctx.lines[#ctx.lines + 1] = "tick failed: " .. tostring(err)
            pcall(T.writeFile, ctx.lines, ctx.fileName)
        end
    end
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if T.active == nil and #T.queue == 0 then return end
        T.onTick(J.nowMs())
    end)
end

return T
