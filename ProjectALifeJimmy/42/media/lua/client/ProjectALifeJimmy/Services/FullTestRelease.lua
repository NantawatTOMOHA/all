-- Full test station (part 3): the 0.6 checks.
--   clothing  a container marked a Clothing store with the Bases section's own action; a cap, a jacket and a bag put in
--             (the store counts 2 clothes: a bag isn't one); a resident dressed with the cap through the People sheet's
--             own action (it leaves the store, shows in their plan and on their body within 2 game minutes), swapped for a
--             second hat (the cap back in the store), Take off (the slot empty, the hat back), Profile default (the store's
--             hat back, the profile's own clothes again); tidied.
--   quarters  every container in Quarters: the Weapons and Ammo stores unmarked for the part, the base's switch on with the
--             Bases section's action, a gun and its rounds put in a quarters container that isn't a store and another gun in
--             a Main-building container: the stores count the quarters' (never the Main one's), a resident given that gun
--             (the People sheet's Weapon pick) fetches it from the quarters; the switch off: no longer counted. Tidied.
--   windows   My people through every section (People with a person picked and their portrait while near), opened on
--             Bases the way right-click > Bases > Base manager does (its plan, the floor switch when it has floors, the
--             Overview's counts), then resized to its smallest and back with saving off; the Trade window on a resident,
--             its smallest and back: each action, and every draw while they show, with Lua errors caught; the fit checks;
--             everything closed.
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua and FullTestLife.lua (the store tiles). Every
-- number is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
require "ProjectALifeJimmy/Services/FullTestBase"
require "ProjectALifeJimmy/Services/FullTestLife"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv, T, Lf = F.W, F.Mv, J.SelfTest, F.life

local Rl = F.release or {}
F.release = Rl
Rl.items = { cap = "Base.Hat_BaseballCap", hat = "Base.Hat_WoolyHat", jacket = "Base.Jacket_Black", bag = "Base.Bag_Schoolbag" }
Rl.guns = { { gun = "Base.Pistol2", rounds = "Base.Bullets45Box" }, { gun = "Base.Pistol", rounds = "Base.Bullets9mmBox" } }
Rl.dressMinutes = 2        -- the body shows a change within a game minute (Clothes.tick): two to be sure ...
Rl.dressMinMs = 10000      -- ... but never less than this
Rl.dressMs = 60000         -- each dressing step's timeout
Rl.fetchMs = 150000        -- the gun fetched from the quarters (the stores station's arming)
Rl.settleTicks = 2         -- ticks (250 ms each) every window action gets to draw before the next one
Rl.treeDepth = 6           -- how deep into a window's children the draw watch goes
Rl.applianceWords = { "fridge", "freezer", "stove", "oven", "microwave", "barbecue", "grill", "fireplace", "washer", "dryer", "bin", "trash", "garbage" }

local function R() return J.Residents end
local function S(ctx) return Mv.state(ctx) end
local function key(x, y, z) return tostring(x) .. "," .. tostring(y) .. "," .. tostring(math.floor(tonumber(z) or 0)) end

-- ---------------------------------------------------------------- the base's containers
function Rl.appliance(containerType)
    local t = string.lower(tostring(containerType or ""))
    for _, word in ipairs(Rl.applianceWords) do if string.find(t, word, 1, true) then return true end end
    return false
end

function Rl.quartersRooms(ctx)
    local out = {}
    for _, a in ipairs(ctx.rooms or {}) do if a.roomId ~= nil then out[a.roomId] = true end end
    return out
end

function Rl.storeTiles(base)
    local out = {}
    for _, st in ipairs(J.BaseAreas.storesOf(base)) do out[key(st.x, st.y, st.z)] = true end
    return out
end

-- The first container of the house's survey (FullTestBase's layout) that isn't on a store tile or in avoid and that fn
-- takes, as plain data { x, y, z, type, roomId, room }, or nil.
function Rl.pick(layout, storeTiles, fn, avoid)
    for _, c in ipairs(type(layout) == "table" and layout.containers or {}) do
        local k = key(c.x, c.y, c.z)
        if not storeTiles[k] and not (avoid and avoid[k]) and fn(c) then return c end
    end
    return nil
end

-- A container outside the quarters, not an appliance: the Clothing store, and the Main building's gun.
function Rl.mainContainer(ctx, avoid)
    local quarters = Rl.quartersRooms(ctx)
    return Rl.pick(ctx.ft.layout, Rl.storeTiles(ctx.base), function(c) return not (c.roomId ~= nil and quarters[c.roomId]) and not Rl.appliance(c.type) end, avoid)
end

-- A quarters container that isn't a store: the base station's control container, else one from the survey.
function Rl.quartersContainer(ctx)
    local stores = Rl.storeTiles(ctx.base)
    local c = ctx.ft.base and ctx.ft.base.control
    if c ~= nil and not stores[key(c.x, c.y, c.z)] then return c end
    local quarters = Rl.quartersRooms(ctx)
    return Rl.pick(ctx.ft.layout, stores, function(q) return q.roomId ~= nil and quarters[q.roomId] == true and not Rl.appliance(q.type) end)
end

function Rl.loaded(c) return c ~= nil and #Lf.tileBoxes(c) > 0 end

-- What the faction window's Stores line reads now (Stores.readStores, then readings): { [kind] = row }, or nil.
function Rl.counts(base)
    local stores = R() and R().stores
    if stores == nil then return nil end
    if not pcall(stores.readStores, base, J.worldHours()) then return nil end
    local out = {}
    for _, row in ipairs(stores.readings(base) or {}) do out[row.k] = row end
    return out
end

function Rl.n(counts, kind)
    local row = type(counts) == "table" and counts[kind] or nil
    return row and tonumber(row.n) or nil
end

-- ---------------------------------------------------------------- the windows' own actions
function Rl.closeFaction()
    local FW = J.FactionWindow
    if FW == nil or FW.window == nil then return false end
    if J.FactionPeople then pcall(J.FactionPeople.dropPortrait) end
    pcall(function()
        FW.window:setVisible(false)
        FW.window:removeFromUIManager()
    end)
    FW.window = nil
    return true
end

function Rl.factionOpen()
    local FW = J.FactionWindow
    if FW == nil or FW.window == nil then return false end
    local _, visible = J.call(FW.window, "isVisible")
    return visible == true
end

-- A People sheet pick ({ op = "dress" | "arm", ... }), sent as the window sends it (Menu.run: the command itself in single
-- player). Its answer is the report it sends back (a closed window is closed again): true, or false and the report's
-- note; nil when no report came back.
function Rl.act(ctx, args)
    local FW = J.FactionWindow
    local wasOpen = Rl.factionOpen()
    local before = FW and FW.report
    local ok, err = pcall(J.Menu.run, ctx.player, "factionAction", args)
    local report = FW and FW.report
    if not wasOpen then Rl.closeFaction() end
    if not ok then return false, "error: " .. tostring(err) end
    if type(report) ~= "table" or report == before then return nil, "no answer" end
    return report.noteBad ~= true, tostring(J.shown(report.note))
end

-- A Bases section edit ({ op = "store" | "quartersStores", ... }), sent as the window sends it.
function Rl.baseAct(ctx, args)
    local ok, err = pcall(J.BaseAreaMenu.send, ctx.player, args)
    if not ok then return false, "error: " .. tostring(err) end
    return true
end

-- ---------------------------------------------------------------- clothes
-- A resident to dress: at home, on screen, on no mission (not the guard when there's anyone else).
function Rl.dresser(ctx)
    for _, uid in ipairs(Lf.spare(ctx)) do if W.shell(uid) ~= nil then return uid end end
    if ctx.guard and W.shell(ctx.guard) ~= nil then return ctx.guard end
    return nil
end

function Rl.given(uid)
    local res = R() and R().residentOf(W.record(uid)) or nil
    return res and type(res.clothes) == "table" and res.clothes or nil
end

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end
Rl.copy = copy

function Rl.locOf(fullType)
    local _, loc = J.ClothingSlots.whereOfType(fullType)
    return loc
end

-- The type worn at loc in a list of item types (false: nothing there).
function Rl.atLoc(types, loc)
    for _, t in ipairs(types or {}) do if Rl.locOf(t) == loc then return t end end
    return false
end

-- What A-Life's plan for them puts at loc (with their given clothes: Clothes.applyPlan), false for nothing, nil when the
-- plan can't be read.
function Rl.planAt(uid, loc)
    local h = ProjectALife and ProjectALife.ProfileHydrator
    local record = W.record(uid)
    if h == nil or type(h.plan) ~= "function" or record == nil then return nil end
    local ok, plan = pcall(h.plan, record)
    if not ok or type(plan) ~= "table" or type(plan.clothing) ~= "table" then return nil end
    local types = {}
    for _, e in ipairs(plan.clothing) do types[#types + 1] = e.itemType end
    return Rl.atLoc(types, loc)
end

-- What their body wears at loc (the lists A-Life writes when it dresses a shell), false for nothing, nil off screen.
function Rl.bodyAt(uid, loc)
    local _, data = J.call(W.shell(uid), "getModData")
    if type(data) ~= "table" then return nil end
    return Rl.atLoc(type(data.ProjectALifeClothingTypes) == "table" and data.ProjectALifeClothingTypes or {}, loc)
end

-- Is everything as want says? want = { given = type | "none" | nil, worn = type | false | { never = type }, delta =
-- { [type] = n } against cl.before }. Returns ok, the problems, and what it saw.
function Rl.dressState(cl, want)
    local problems = {}
    for t, d in pairs(want.delta or {}) do
        local now = Lf.tileCount(cl.c, t)
        if now ~= (cl.before[t] or 0) + d then problems[#problems + 1] = string.format("%s in the store %d -> %d (want %d)", t, cl.before[t] or 0, now, (cl.before[t] or 0) + d) end
    end
    local given = Rl.given(cl.uid)
    local slot = given and given[cl.loc] or nil
    local g = type(slot) == "table" and (slot.none == true and "none" or slot.t) or nil
    if g ~= want.given then problems[#problems + 1] = "given " .. tostring(g) .. " (want " .. tostring(want.given) .. ")" end
    local plan, body = Rl.planAt(cl.uid, cl.loc), Rl.bodyAt(cl.uid, cl.loc)
    local function matches(v)
        if type(want.worn) == "table" then return v ~= want.worn.never end
        return v == want.worn
    end
    if plan ~= nil and not matches(plan) then problems[#problems + 1] = "the plan has " .. tostring(plan) .. " at " .. tostring(cl.loc) end
    if body ~= nil and not matches(body) then problems[#problems + 1] = "the body wears " .. tostring(body) .. " at " .. tostring(cl.loc) end
    local seen = string.format("plan %s, body %s", plan == nil and "unread" or tostring(plan), body == nil and "off screen" or tostring(body))
    return #problems == 0, problems, seen, body == nil
end

-- One People sheet pick for the dressed resident, then (check) wait until want holds: within max(Rl.dressMinMs, two game
-- minutes) or FAIL. picks: the args in order (the last is the one tested; the ones before set it up).
local function dressStep(id, picks, want, opts)
    opts = opts or {}
    return { id = id, needs = "residents", timeoutMs = Rl.dressMs,
        skipIf = function(ctx) local cl = S(ctx).cl if cl == nil or cl.uid == nil then return "nobody was dressed (see the steps before)" end end,
        start = function(ctx)
            local cl = S(ctx).cl
            if opts.before then
                local why = opts.before(ctx, cl)
                if why then return "SKIP", why end
            end
            cl.before = {}
            for _, t in pairs(Rl.items) do cl.before[t] = Lf.tileCount(cl.c, t) end
            for _, pick in ipairs(picks(cl)) do
                local ok, note = Rl.act(ctx, pick)
                if ok == false then return "FAIL", string.format("%s %s for %s was refused: %s", tostring(pick.item), tostring(pick.location or pick.group), Mv.name(cl.uid), tostring(note)) end
            end
            cl.limitMs = math.max(Rl.dressMinMs, F.gm(Rl.dressMinutes))
        end,
        check = function(ctx, elapsed)
            local cl = S(ctx).cl
            local ok, problems, seen, offScreen = Rl.dressState(cl, want)
            if ok then
                return offScreen and "WARN" or "PASS", opts.pass(cl) .. " (" .. seen .. ")" .. (offScreen and ": off screen, the body wasn't checked" or "")
            end
            if elapsed > cl.limitMs then return "FAIL", table.concat(problems, "; ") .. string.format(" after %d s", math.floor(elapsed / 1000)) end
            return nil
        end,
        onTimeout = function(ctx)
            local cl = S(ctx).cl
            local _, problems = Rl.dressState(cl, want)
            return table.concat(problems, "; ")
        end }
end

local function clothingSteps(steps)
    local I = Rl.items
    -- The Bases section's Store > Clothing on a container outside the quarters; a cap, a jacket and a bag: 2 clothes.
    steps[#steps + 1] = { id = "clothing store", needs = "residents", start = function(ctx)
        local s, base, B = S(ctx), ctx.base, J.BaseAreas
        if R().dress == nil or R().stores == nil or J.ClothingSlots == nil then return "SKIP", "clothes from a store aren't loaded here" end
        local c = Rl.mainContainer(ctx)
        if c == nil then return "SKIP", "no container outside the quarters that isn't a store (or an appliance)" end
        if not Rl.loaded(c) then return "SKIP", "the container at " .. Mv.xyz(c) .. " isn't loaded" end
        local had = B.storeAt(base, c.x, c.y, c.z)
        local was = had and type(had.kinds) == "table" and had.kinds.clothing == true
        Rl.baseAct(ctx, { op = "store", baseId = base.id, x = c.x, y = c.y, z = c.z, kind = "clothing", on = true })
        local entry = B.storeAt(base, c.x, c.y, c.z)
        if not (entry and type(entry.kinds) == "table" and entry.kinds.clothing == true) then
            return "FAIL", "Store > Clothing didn't mark " .. Mv.xyz(c) .. ": " .. tostring(B.lastAnswer)
        end
        if not was then F.undo(ctx, { kind = "storeKind", baseId = base.id, x = c.x, y = c.y, z = c.z or 0, store = "clothing", part = "clothing" }) end
        local n0 = Rl.n(Rl.counts(base), "clothing") or 0
        local entryItems = F.undo(ctx, { kind = "tileItems", x = c.x, y = c.y, z = c.z or 0, items = {}, part = "clothing" })
        for _, t in ipairs({ I.cap, I.jacket, I.bag }) do
            local n = Lf.addTo(c, t, 1)
            entryItems.items[t] = (entryItems.items[t] or 0) + n
            if n < 1 then return "SKIP", "couldn't put a " .. t .. " in the store" end
        end
        local n1 = Rl.n(Rl.counts(base), "clothing")
        s.cl = { c = { x = c.x, y = c.y, z = c.z or 0 }, items = entryItems, before = {} }
        local detail = string.format("%s %s (%s) marked Clothing; with a cap, a jacket and a bag put in it counts %s -> %s clothes", tostring(c.type), Mv.xyz(c),
            tostring(c.room), tostring(n0), tostring(n1))
        if n1 == nil then return "FAIL", detail .. ": the stores have no Clothing row" end
        if n1 - n0 ~= 2 then return "FAIL", detail .. " (want +2: a bag isn't clothing)" end
        return "PASS", detail .. " (the bag isn't one)"
    end }

    steps[#steps + 1] = dressStep("dress: the cap",
        function(cl) return { { op = "dress", uid = cl.uid, location = cl.loc, item = I.cap } } end,
        { given = I.cap, worn = I.cap, delta = { [I.cap] = -1 } },
        { before = function(ctx, cl)
            if cl == nil then return "no Clothing store" end
            local uid = Rl.dresser(ctx)
            if uid == nil then return "no resident at home on screen" end
            cl.loc = Rl.locOf(I.cap)
            if cl.loc == nil then return "the game doesn't say where a cap goes" end
            cl.uid = uid
            local given = Rl.given(uid)
            F.undo(ctx, { kind = "residentClothes", uid = uid, value = given and copy(given) or false, part = "clothing" })
        end,
          pass = function(cl) return Mv.name(cl.uid) .. " got the cap: it left the store and they wear it" end })
    -- (the first pick chooses the resident: it needs only the store)
    steps[#steps].skipIf = function(ctx) if S(ctx).cl == nil then return "no Clothing store (see clothing store)" end end

    steps[#steps + 1] = dressStep("dress: another hat",
        function(cl) return { { op = "dress", uid = cl.uid, location = cl.loc, item = I.hat } } end,
        { given = I.hat, worn = I.hat, delta = { [I.hat] = -1, [I.cap] = 1 } },
        { before = function(ctx, cl)
            local n = Lf.addTo(cl.c, I.hat, 1)
            cl.items.items[I.hat] = (cl.items.items[I.hat] or 0) + n
            if n < 1 then return "couldn't put a second hat in the store" end
        end,
          pass = function(cl) return Mv.name(cl.uid) .. " swapped to the second hat: the cap is back in the store" end })

    steps[#steps + 1] = dressStep("dress: take off",
        function(cl) return { { op = "dress", uid = cl.uid, location = cl.loc, item = "none" } } end,
        { given = "none", worn = false, delta = { [I.hat] = 1 } },
        { pass = function(cl) return "Take off: " .. Mv.name(cl.uid) .. "'s " .. tostring(cl.loc) .. " slot is empty and the hat is back in the store" end })

    steps[#steps + 1] = dressStep("dress: profile default",
        function(cl) return { { op = "dress", uid = cl.uid, location = cl.loc, item = I.hat },
            { op = "dress", uid = cl.uid, group = J.ClothingSlots.groupOf(cl.loc), item = "default" } } end,
        { given = nil, worn = { never = I.hat }, delta = { [I.hat] = 0 } },
        { pass = function(cl) return "given the hat again, then Profile default: the hat is back in the store and " .. Mv.name(cl.uid) .. " wears the profile's own" end })

    steps[#steps + 1] = { id = "clothing tidy", start = function(ctx) return Rl.tidyPart(ctx, "clothing") end }
end

-- Undo this station's entries of one part (they'd go with the station's tidy anyway: the next part starts clean).
function Rl.tidyPart(ctx, part)
    local done, failed = F.runUndo(ctx.player, function(e) return e.station == ctx.ft.station and e.part == part end)
    if #failed > 0 then return "WARN", "couldn't undo: " .. table.concat(failed, "; ") end
    return "PASS", done .. " change(s) undone"
end

-- ---------------------------------------------------------------- every container in Quarters
-- The resident to arm and the gun for them: on screen, at home, on no mission, not carrying that gun already (the stores
-- station gives the guard a pistol). uid, { gun, rounds } or nil.
function Rl.armer(ctx)
    local list = Lf.spare(ctx)
    if ctx.guard then list[#list + 1] = ctx.guard end
    for _, pair in ipairs(Rl.guns) do
        for _, uid in ipairs(list) do
            local rec = W.record(uid)
            local m = rec and type(rec.memory) == "table" and rec.memory or nil
            local has = m and type(m.jimmyWeapon) == "table" and m.jimmyWeapon.fullType or nil
            if m and W.shell(uid) ~= nil and rec.lifecycle == "active" and m.jimmyMission == nil and has ~= pair.gun then return uid, pair end
        end
    end
    return nil
end

local function quartersSteps(steps)
    local function Mg() return R().manage end
    -- The Weapons and Ammo stores unmarked (undone with the part), a quarters container and a Main one chosen.
    steps[#steps + 1] = { id = "quarters: set up", needs = "residents", start = function(ctx)
        local s, base, B = S(ctx), ctx.base, J.BaseAreas
        if type(B.usesQuarters) ~= "function" or R().stores == nil or type(R().stores.quartersTiles) ~= "function" then
            return "SKIP", "every container in Quarters isn't in this version"
        end
        local qc = Rl.quartersContainer(ctx)
        if qc == nil then return "SKIP", "no container in the quarters that isn't a store" end
        if not Rl.loaded(qc) then return "SKIP", "the quarters' container at " .. Mv.xyz(qc) .. " isn't loaded" end
        local uid, pair = Rl.armer(ctx)
        if uid == nil then return "SKIP", "no resident at home on screen to arm" end
        local first = Lf.armedFirst(ctx, uid)
        if first then return "SKIP", Mv.name(first) .. " is put away with no weapon: the weapons tick would arm them with the test gun first" end
        local unmarked = {}
        for _, kind in ipairs({ "weapons", "ammo" }) do
            for _, st in ipairs(B.storesOf(base, kind)) do
                Rl.baseAct(ctx, { op = "store", baseId = base.id, x = st.x, y = st.y, z = st.z or 0, kind = kind, on = false })
                local entry = B.storeAt(base, st.x, st.y, st.z)
                if entry and type(entry.kinds) == "table" and entry.kinds[kind] then return "FAIL", "couldn't unmark the " .. kind .. " store at " .. Mv.xyz(st) .. ": " .. tostring(B.lastAnswer) end
                F.undo(ctx, { kind = "storeKindOn", baseId = base.id, x = st.x, y = st.y, z = st.z or 0, store = kind, part = "quarters" })
                unmarked[#unmarked + 1] = kind .. " " .. Mv.xyz(st)
            end
        end
        local mc = Rl.mainContainer(ctx, { [key(qc.x, qc.y, qc.z)] = true })
        if mc ~= nil and not Rl.loaded(mc) then mc = nil end
        s.q = { qc = { x = qc.x, y = qc.y, z = qc.z or 0 }, mc = mc and { x = mc.x, y = mc.y, z = mc.z or 0 } or nil, uid = uid, pair = pair,
            was = B.usesQuarters(base) == true }
        return "PASS", string.format("quarters container %s (%s, %s)%s; %s unmarked; %s gets the %s", Mv.xyz(qc), tostring(qc.type), tostring(qc.room),
            mc and string.format(", Main-building container %s (%s, %s)", Mv.xyz(mc), tostring(mc.type), tostring(mc.room)) or ", no Main-building container to check against",
            #unmarked > 0 and table.concat(unmarked, ", ") or "no store", Mv.name(uid), pair.gun)
    end }

    -- The switch on (Bases section > Base... > Use every container in Quarters); the gun and rounds counted, the Main one not.
    steps[#steps + 1] = { id = "quarters: switch on", needs = "residents",
        skipIf = function(ctx) if S(ctx).q == nil then return "not set up" end end,
        start = function(ctx)
            local q, base, B = S(ctx).q, ctx.base, J.BaseAreas
            F.undo(ctx, { kind = "quartersStores", baseId = base.id, value = q.was, part = "quarters" })
            Rl.baseAct(ctx, { op = "quartersStores", baseId = base.id, on = true })
            if not B.usesQuarters(base) then return "FAIL", "the switch didn't go on: " .. tostring(B.lastAnswer) end
            local before = Rl.counts(base)
            local entry = F.undo(ctx, { kind = "tileItems", x = q.qc.x, y = q.qc.y, z = q.qc.z, items = {}, part = "quarters" })
            local gun, rounds = Lf.addTo(q.qc, q.pair.gun, 1), Lf.addTo(q.qc, q.pair.rounds, 1)
            entry.items[q.pair.gun], entry.items[q.pair.rounds] = gun, rounds
            if gun < 1 or rounds < 1 then return "SKIP", "couldn't put the " .. q.pair.gun .. " and its rounds in the quarters' container" end
            if q.mc then
                local mEntry = F.undo(ctx, { kind = "tileItems", x = q.mc.x, y = q.mc.y, z = q.mc.z, items = {}, part = "quarters" })
                mEntry.items[q.pair.gun] = Lf.addTo(q.mc, q.pair.gun, 1)
            end
            q.qGuns, q.mGuns = Lf.tileCount(q.qc, q.pair.gun), q.mc and Lf.tileCount(q.mc, q.pair.gun) or nil
            local after = Rl.counts(base)
            local w0, w1, a0, a1 = Rl.n(before, "weapons") or 0, Rl.n(after, "weapons"), Rl.n(before, "ammo") or 0, Rl.n(after, "ammo")
            local detail = string.format("switch on; with a %s and its rounds in the quarters%s the stores count weapons %s -> %s, ammo %s -> %s", q.pair.gun,
                q.mc and " and another gun in the Main building" or "", tostring(w0), tostring(w1), tostring(a0), tostring(a1))
            if w1 == nil or a1 == nil then return "FAIL", detail .. ": no Weapons or Ammo row with the switch on" end
            if w1 - w0 == 2 then return "FAIL", detail .. ": the Main building's gun was counted" end
            if w1 - w0 ~= 1 or a1 - a0 ~= 1 then return "FAIL", detail .. " (want +1 each)" end
            return "PASS", detail
        end }

    -- The People sheet's Weapon pick: they fetch it from the quarters (not the Main building).
    steps[#steps + 1] = { id = "quarters: gun fetched", needs = "residents", timeoutMs = Rl.fetchMs, timeoutStatus = "WARN",
        skipIf = function(ctx) local q = S(ctx).q if q == nil or q.qGuns == nil then return "no gun in the quarters" end end,
        start = function(ctx)
            local q = S(ctx).q
            local res = R().residentOf(W.record(q.uid))
            F.undo(ctx, { kind = "loadout", uid = q.uid, value = res and res.loadout or false, part = "quarters" })
            local ok, note = Rl.act(ctx, { op = "arm", uid = q.uid, weapon = q.pair.gun })
            if ok == false then return "FAIL", "the Weapon pick was refused: " .. tostring(note) end
        end,
        check = function(ctx)
            local q = S(ctx).q
            if Mg().fetching[q.uid] then q.fetched = true end
            local rec = W.record(q.uid)
            local weapon = rec and type(rec.memory.jimmyWeapon) == "table" and rec.memory.jimmyWeapon.fullType or nil
            local qNow, mNow = Lf.tileCount(q.qc, q.pair.gun), q.mc and Lf.tileCount(q.mc, q.pair.gun) or nil
            if mNow ~= nil and mNow < q.mGuns then return "FAIL", string.format("the Main building's %s went (%d -> %d): its containers aren't stores", q.pair.gun, q.mGuns, mNow) end
            if weapon == q.pair.gun and Mg().fetching[q.uid] == nil and qNow < q.qGuns then
                return "PASS", string.format("%s fetched the %s from the quarters (%d -> %d)%s", Mv.name(q.uid), q.pair.gun, q.qGuns, qNow,
                    q.mc and ", the Main building's untouched" or "")
            end
            return nil
        end,
        onTimeout = function(ctx)
            local q = S(ctx).q
            return string.format("%s%s in %d s (quarters %d -> %d): %s", Mv.name(q.uid), q.fetched and " set off but never swapped" or " was never sent (tickFetch)",
                Rl.fetchMs / 1000, q.qGuns, Lf.tileCount(q.qc, q.pair.gun), W.explain(q.uid))
        end }

    steps[#steps + 1] = { id = "quarters: switch off", needs = "residents",
        skipIf = function(ctx) if S(ctx).q == nil then return "not set up" end end,
        start = function(ctx)
            local base, B = ctx.base, J.BaseAreas
            Rl.baseAct(ctx, { op = "quartersStores", baseId = base.id, on = false })
            if B.usesQuarters(base) then return "FAIL", "the switch didn't go off: " .. tostring(B.lastAnswer) end
            local counts = Rl.counts(base)
            local w, a = Rl.n(counts, "weapons"), Rl.n(counts, "ammo")
            if w ~= nil or a ~= nil then return "FAIL", string.format("switched off with no Weapons or Ammo store marked, the stores still count weapons %s, ammo %s", tostring(w), tostring(a)) end
            return "PASS", "switched off: no Weapons or Ammo row (the quarters aren't counted)"
        end }

    steps[#steps + 1] = { id = "quarters tidy", start = function(ctx) return Rl.tidyPart(ctx, "quarters") end }
end

-- ---------------------------------------------------------------- windows: Lua errors while they show
-- A window draws in the game's render pass, not in a step, and our windows call their draw functions inside a pcall of
-- their own (an error would only be a popup in -debug). Rl.watch wraps an element's prerender / render (and its
-- children's) and a module's draw* functions so an error is recorded with where it was; Rl.unwatch puts them back.
Rl.watched = Rl.watched or {}
Rl.seen = Rl.seen or {}

function Rl.wrap(obj, name, errs, label)
    if type(obj) ~= "table" or type(obj[name]) ~= "function" then return end
    Rl.seen[obj] = Rl.seen[obj] or {}
    if Rl.seen[obj][name] then return end
    local fn = obj[name]
    Rl.seen[obj][name] = true
    obj[name] = function(...)
        local ok, a, b, c = pcall(fn, ...)
        if not ok then
            local text = label .. "." .. name .. ": " .. tostring(a)
            local dup = false
            for _, e in ipairs(errs) do if e == text then dup = true end end
            if not dup then errs[#errs + 1] = text end
            return nil
        end
        return a, b, c
    end
    Rl.watched[#Rl.watched + 1] = { obj = obj, name = name, fn = fn }
end

function Rl.watchTree(el, errs, label, depth)
    if type(el) ~= "table" or (depth or 0) < 0 then return end
    Rl.wrap(el, "prerender", errs, label)
    Rl.wrap(el, "render", errs, label)
    for _, child in pairs(type(el.children) == "table" and el.children or {}) do Rl.watchTree(child, errs, label, (depth or 0) - 1) end
end

function Rl.watchModule(mod, errs, label)
    if type(mod) ~= "table" then return end
    local names = {}
    for k, v in pairs(mod) do if type(k) == "string" and type(v) == "function" and string.sub(k, 1, 4) == "draw" then names[#names + 1] = k end end
    for _, k in ipairs(names) do Rl.wrap(mod, k, errs, label) end
end

function Rl.unwatch()
    for i = #Rl.watched, 1, -1 do
        local w = Rl.watched[i]
        w.obj[w.name] = w.fn
    end
    Rl.watched, Rl.seen = {}, {}
end

-- Every faction window module (FactionWindow, FactionPeople, FactionCards, FactionHome, ...).
function Rl.factionModules()
    local out = {}
    for k, v in pairs(J) do
        if type(k) == "string" and type(v) == "table" and string.sub(k, 1, 7) == "Faction" then out[#out + 1] = { k, v } end
    end
    return out
end

-- Close every window this station opens, and put the draws back (the windows steps' undo: a stop mid-step).
function Rl.closeAll()
    Rl.closeFaction()
    local FW = J.FactionWindow
    if FW ~= nil then FW.noSave = nil end
    local G = J.GiftWindow
    if G ~= nil and G.window ~= nil and type(G.close) == "function" then pcall(G.close, G.window) end
    if G ~= nil then G.noSave = nil end
    Rl.unwatch()
    return true
end

-- Run a window step's actions one a tick (each in pcall, an error recorded), leaving Rl.settleTicks ticks between for the
-- game to draw what changed. True when they're all done (and drawn).
function Rl.runQueue(w)
    if w.wait > 0 then w.wait = w.wait - 1 return false end
    local a = table.remove(w.queue, 1)
    if a == nil then return true end
    local ok, err = pcall(a.fn)
    if not ok then w.errs[#w.errs + 1] = a.label .. ": " .. tostring(err) end
    w.done[#w.done + 1] = a.label
    w.wait = Rl.settleTicks
    return false
end

-- A self-test step's verdict by id (the fit checks): status, detail.
function Rl.selfTest(ctx, id)
    for _, s in ipairs(T.steps or {}) do
        if s.id == id then
            local ok, st, detail = pcall(s.start, ctx)
            if not ok then return "FAIL", "error: " .. tostring(st) end
            return st, detail
        end
    end
    return "SKIP", "no self-test step '" .. id .. "'"
end

local function windowStep(id, needs, setup, finish)
    return { id = id, needs = needs, timeoutMs = 60000,
        start = function(ctx)
            local w = { errs = {}, queue = {}, done = {}, wait = 0, notes = {}, problems = {} }
            S(ctx).windows = w
            local why = setup(ctx, w)
            if why then return "SKIP", why end
            F.undo(ctx, { kind = "closeWindows", part = "windows" })
        end,
        check = function(ctx)
            local w = S(ctx).windows
            if not Rl.runQueue(w) then return nil end
            local okF, extra = pcall(finish, ctx, w)
            if not okF then w.errs[#w.errs + 1] = "the checks: " .. tostring(extra) end
            Rl.tidyPart(ctx, "windows")
            local detail = table.concat(w.done, ", ") .. (#w.notes > 0 and ("; " .. table.concat(w.notes, "; ")) or "")
            if #w.errs > 0 then return "FAIL", #w.errs .. " Lua error(s): " .. table.concat(w.errs, " | ") .. " (" .. detail .. ")" end
            if #w.problems > 0 then return "FAIL", table.concat(w.problems, "; ") .. " (" .. detail .. ")" end
            return "PASS", detail
        end,
        onTimeout = function(ctx)
            local w = S(ctx).windows or { done = {} }
            Rl.tidyPart(ctx, "windows")
            return "stuck after " .. table.concat(w.done, ", ")
        end }
end

-- People: a resident on screen picked on the sheet; their portrait while they're near.
function Rl.pickPerson(ctx, w)
    local FW, P = J.FactionWindow, J.FactionPeople
    local uid
    for _, r in ipairs(F.residents(ctx)) do if uid == nil and W.shell(r.uid) ~= nil then uid = r.uid end end
    if uid == nil then w.notes[#w.notes + 1] = "nobody on screen: no portrait to check" return end
    local at = FW.rowOf(uid)
    if at == nil then w.problems[#w.problems + 1] = Mv.name(uid) .. " isn't in the People list" return end
    FW.list.selected = at
    FW.showPerson()
    if type(FW.inJournal) == "function" and FW.inJournal() then   -- (the journal's person view gives its portrait the body when it next draws: Release check 0.8.1)
        w.notes[#w.notes + 1] = Mv.name(uid) .. " picked on People in the journal"
        return
    end
    local portrait = P and P.portrait or nil
    if type(ISUI3DModel) == "table" and not (type(portrait) == "table" and portrait.uid == uid) then
        w.problems[#w.problems + 1] = Mv.name(uid) .. " is near but their sheet has no portrait"
    else
        w.notes[#w.notes + 1] = Mv.name(uid) .. " picked on People, with their portrait"
    end
end

-- A window's size step pair: to its smallest (every part laid out again with nothing wrong) and back, with saving off so
-- the player's saved place never sees the test's sizes. resize(w, h) returns the fit at that size ({ problems }).
local function sizeSteps(w, key, label, mod, resize, smallest)
    w.queue[#w.queue + 1] = { label = "smallest", fn = function()
        if mod.window == nil then return end
        local was = J.WindowGeom.geometry(mod.window)
        w[key] = was
        mod.noSave = true   -- (the test's sizes never reach the player's saved place)
        local minW, minH = smallest()
        local fit = resize(minW, minH)
        local bad = fit and fit.problems or { "no layout" }
        if #bad > 0 then w.problems[#w.problems + 1] = label .. " at its smallest (" .. minW .. " x " .. minH .. "): " .. table.concat(bad, ", ")
        else w.notes[#w.notes + 1] = label .. " smallest " .. minW .. " x " .. minH .. " fits" end
    end }
    w.queue[#w.queue + 1] = { label = "size back", fn = function()
        local was = w[key]
        if mod.window ~= nil and was ~= nil then
            local fit = resize(was.w, was.h)
            if fit and #fit.problems > 0 then w.problems[#w.problems + 1] = label .. " back at " .. was.w .. " x " .. was.h .. ": " .. table.concat(fit.problems, ", ") end
        end
        mod.noSave = nil
    end }
end

local function windowSteps(steps)
    -- My people with every section, the Bases section's plan and floors (opened the way right-click > Bases > Base manager
    -- does), then its smallest size and back
    steps[#steps + 1] = windowStep("windows: My people", "residents",
        function(ctx, w)
            local FW, N, M, Pl = J.FactionWindow, J.FactionNav, J.BaseManager, J.BaseManagerPlan
            if FW == nil or N == nil then return "no My people window here" end
            Rl.closeFaction()
            for _, m in ipairs(Rl.factionModules()) do Rl.watchModule(m[2], w.errs, m[1]) end
            if M ~= nil then Rl.watchModule(M, w.errs, "Bases") end
            if Pl ~= nil then Rl.watchModule(Pl, w.errs, "BasesPlan") end
            w.queue[#w.queue + 1] = { label = "open", fn = function()
                J.Menu.run(ctx.player, "factionReport")
                if FW.window == nil then w.problems[#w.problems + 1] = "My people didn't open" end
                Rl.watchTree(FW.window, w.errs, "My people", Rl.treeDepth)
            end }
            for _, sec in ipairs(N.sections) do
                w.queue[#w.queue + 1] = { label = sec.id, fn = function()
                    if FW.window == nil then return end
                    if not FW.showSection(sec.id) then w.problems[#w.problems + 1] = "no " .. sec.id .. " section" return end
                    if sec.id == "people" then Rl.pickPerson(ctx, w) end
                    Rl.watchTree(FW.window, w.errs, "My people", Rl.treeDepth)   -- (what the section made since)
                end }
            end
            if M ~= nil and Pl ~= nil then
                w.queue[#w.queue + 1] = { label = "Base manager (opens Bases)", fn = function()
                    if FW.window == nil then return end
                    FW.showSection("home")
                    J.emit("openBasesManager")   -- (right-click > Bases > Base manager...)
                    if FW.section ~= "bases" then w.problems[#w.problems + 1] = "Base manager didn't open My people on Bases (" .. tostring(FW.section) .. ")" return end
                    if M.panel ~= FW.sectionPanelOf("bases") then w.problems[#w.problems + 1] = "the Bases section isn't built in My people" return end
                    M.baseId, M.sig = ctx.base.id, nil
                    M.showTab("plan")
                    M.refresh()
                end }
                w.queue[#w.queue + 1] = { label = "plan", fn = function()
                    if M.panel ~= nil and (M.planLay == nil or #(M.planLay.items or {}) == 0) then w.problems[#w.problems + 1] = "the plan drew nothing for the test base" end
                end }
                w.queue[#w.queue + 1] = { label = "floors", fn = function()
                    local base = J.BaseAreas.base(ctx.base.id)
                    local floors = base and Pl.floors(base) or {}
                    if #floors < 2 then w.notes[#w.notes + 1] = "one floor: no floor switch" return end
                    M.nextFloor()
                    w.notes[#w.notes + 1] = #floors .. " floors: switched to " .. tostring(M.floor)
                end }
                w.queue[#w.queue + 1] = { label = "floor back", fn = function() if M.panel ~= nil then M.nextFloor() end end }
                w.queue[#w.queue + 1] = { label = "overview", fn = function()
                    M.showTab("overview")
                    local list = FW.basesList
                    local _, shown = J.call(list, "isVisible")
                    if shown ~= true then w.problems[#w.problems + 1] = "the Overview tab doesn't show the counts" end
                    M.showTab("plan")
                end }
            end
            sizeSteps(w, "fwWas", "My people", FW, FW.resize, function() return FW.minW or 0, FW.minH or 0 end)
        end,
        function(ctx, w)
            local st, detail = Rl.selfTest(ctx, "faction window fits (here)")
            if st == "FAIL" then w.problems[#w.problems + 1] = "fit: " .. tostring(detail) else w.notes[#w.notes + 1] = "fits (" .. tostring(st) .. ")" end
            local st2, detail2 = Rl.selfTest(ctx, "base manager fits (here)")
            if st2 == "FAIL" then w.problems[#w.problems + 1] = "Bases fit: " .. tostring(detail2) else w.notes[#w.notes + 1] = "Bases fits (" .. tostring(st2) .. ")" end
            Rl.closeAll()
        end)

    steps[#steps + 1] = windowStep("windows: Trade", "hand_gifts",
        function(ctx, w)
            local G = J.GiftWindow
            if G == nil or type(G.open) ~= "function" then return "no Trade window here" end
            local uid
            for _, u in ipairs(Lf.spare(ctx)) do if uid == nil and W.shell(u) ~= nil then uid = u end end
            if uid == nil and ctx.guard and W.shell(ctx.guard) ~= nil then uid = ctx.guard end
            if uid == nil then return "no resident on screen to trade with" end
            Rl.watchModule(G, w.errs, "Trade")
            w.queue[#w.queue + 1] = { label = "open on " .. Mv.name(uid), fn = function()
                G.open(ctx.player, { uid = uid, name = Mv.name(uid), record = W.record(uid), shell = W.shell(uid) })
                if G.window == nil then w.problems[#w.problems + 1] = "the Trade window didn't open" end
                Rl.watchTree(G.window, w.errs, "Trade", Rl.treeDepth)
            end }
            w.queue[#w.queue + 1] = { label = "quote", fn = function()
                if G.quote == nil then w.notes[#w.notes + 1] = "no quote yet" end
            end }
            sizeSteps(w, "tradeWas", "Trade", G, G.resize, function()
                local core = getCore()
                local plan = G.plan(core:getScreenWidth(), core:getScreenHeight())
                return plan.minW, plan.minH
            end)
        end,
        function(ctx, w)
            local G = J.GiftWindow
            local core = getCore()
            for _, screen in ipairs({ { core:getScreenWidth(), core:getScreenHeight(), "this screen" }, { 1280, 720, "the smallest screen" } }) do
                local ok, fit = pcall(G.fit, screen[1], screen[2])
                if not ok then w.problems[#w.problems + 1] = "fit failed for " .. screen[3] .. ": " .. tostring(fit)
                elseif fit.w > screen[1] or fit.h > screen[2] or #fit.problems > 0 or #(fit.minProblems or {}) > 0 then
                    w.problems[#w.problems + 1] = string.format("%s %dx%d: window %dx%d%s", screen[3], screen[1], screen[2], fit.w, fit.h,
                        #fit.problems > 0 and (", " .. table.concat(fit.problems, ", ")) or (#(fit.minProblems or {}) > 0 and (", at its smallest: " .. table.concat(fit.minProblems, ", ")) or ""))
                else
                    w.notes[#w.notes + 1] = string.format("fits %s (%dx%d, at least %dx%d, %d rows)", screen[3], fit.w, fit.h, fit.minW or 0, fit.minH or 0, fit.listRows or 0)
                end
            end
            Rl.closeAll()
        end)
end

local function releaseSteps()
    local steps = {}
    steps[#steps + 1] = { id = "stand in the yard", needs = "residents", start = function(ctx)
        local spot = F.base.yardSpot(ctx, 5) or F.base.yardSpot(ctx, 4)
        if spot then W.teleport(ctx.player, spot.x, spot.y, 0) end
        return "INFO", "you stand in the yard" .. (spot and (" at " .. Mv.xyz(spot)) or " (no yard tile: stayed put)")
    end }
    clothingSteps(steps)
    quartersSteps(steps)
    windowSteps(steps)
    return steps
end
Rl.steps = releaseSteps

F.station{ id = "release", nameKey = "IGUI_ALJ_FullTest_Station_Release", order = 90, part = 3, needs = { "base" }, residents = true, minutes = 6, player = "visible",
    build = function() return releaseSteps() end }

-- ---------------------------------------------------------------- undo kinds
-- A store kind turned off for a step: on again.
F.undoKinds.storeKindOn = function(e, player)
    local B = J.BaseAreas
    if B == nil or B.base(e.baseId) == nil then return true, "base gone" end
    local ok, why = B.setStore(e.baseId, e.x, e.y, e.z or 0, e.store, true, B.who(player))
    return ok == true, why
end

F.undoKinds.quartersStores = function(e, player)
    local B = J.BaseAreas
    if B == nil or B.base(e.baseId) == nil then return true, "base gone" end
    local ok, why = B.setQuartersStores(e.baseId, e.value == true, B.who(player))
    return ok == true, why
end

-- Items put on a tile for a step: up to as many of each as went in come out again (wherever they went meanwhile, what's left
-- of them is there; a resident's store clothes go with residentClothes).
F.undoKinds.tileItems = function(e)
    local c = { x = e.x, y = e.y, z = e.z or 0 }
    if #Lf.tileBoxes(c) == 0 then return false, "not loaded", true end
    for t, n in pairs(e.items or {}) do if (tonumber(n) or 0) > 0 then Lf.takeFrom(c, t, n) end end
    return true
end

-- A resident's given clothes as they were before the step (their store clothes went back with the step's own picks).
F.undoKinds.residentClothes = function(e)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(e.uid)
    local res = record and J.Residents and J.Residents.residentOf(record)
    if res == nil then return true, "not a resident any more" end
    local ok = reg.update(e.uid, record.revision, function(r)
        r.memory.jimmyResident.clothes = type(e.value) == "table" and copy(e.value) or nil
    end) ~= nil
    return ok, ok and nil or "record busy", not ok
end

F.undoKinds.closeWindows = function() return Rl.closeAll() end

return Rl
