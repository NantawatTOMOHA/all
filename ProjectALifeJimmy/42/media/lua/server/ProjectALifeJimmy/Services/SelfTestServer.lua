-- Self-test (server side): the admin self-test (shared Services/SelfTest.lua) changes a few of our
-- memory fields on the NPCs it tests, and puts them back afterwards. Admin only.
--   "selftest_snapshot" { uids, fresh }     remember each NPC's test fields as they are now (once; fresh:
--                                           again, forgetting an older one - the self-test starts from now)
--   "selftest_set" { uid, field, value }    set one test field (value nil clears it)
--   "selftest_restore" {}                   put every remembered field back, forget them
-- Only the fields in S.fields: the test never touches anything else in a record.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseCheckServer"
local J = ProjectALifeJimmy

local S = { fields = { jimmyBody = true, jimmyNeeds = true, jimmyInfection = true, jimmyGrief = true }, saved = {} }
J.SelfTestServer = S

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

local function write(uid, fn)
    local reg = actors()
    local record = reg and reg.read(uid)
    if record == nil then return false end
    local ok = pcall(reg.update, uid, record.revision, function(x)
        x.memory = type(x.memory) == "table" and x.memory or {}
        fn(x.memory)
    end)
    return ok
end

function S.snapshot(uids, fresh)
    local reg, count = actors(), 0
    for _, uid in ipairs(type(uids) == "table" and uids or {}) do
        local record = type(uid) == "string" and reg and reg.read(uid) or nil
        if record ~= nil and (fresh == true or S.saved[uid] == nil) then
            local memory = type(record.memory) == "table" and record.memory or {}
            local saved = {}
            for field in pairs(S.fields) do saved[field] = { value = copy(memory[field]) } end
            S.saved[uid] = saved
            count = count + 1
        end
    end
    return count
end

function S.set(uid, field, value)
    if type(uid) ~= "string" or not S.fields[field] then return false end
    if S.saved[uid] == nil then S.snapshot({ uid }) end
    return write(uid, function(memory) memory[field] = copy(value) end)
end

function S.restore()
    local count = 0
    for uid, saved in pairs(S.saved) do
        if write(uid, function(memory) for field, held in pairs(saved) do memory[field] = copy(held.value) end end) then
            count = count + 1
        end
    end
    S.saved = {}
    J.log("self-test: restored " .. count .. " NPC(s)")
    return count
end

-- Questions the self-test asks the server (it has the real answer in multiplayer):
--   "beds" { }           every base this player manages: quarters areas, beds counted now (nil: not
--                        loaded here), the stored count, capacity
--   "hostile" { uids }   A-Life's own "hostile to this player?" for each NPC, and whether it's a resident
--   "standing" { uid }   this player's standing label with the NPC's faction
--   "wake" { }           every stored (dormant) resident of the bases this player manages: would they wake at home
--                        now, and if not why (a dry run of Residents' R.wakeCheck: nothing changes), with the nearest
--                        player's distance (A-Life only tries within Population.spawnDistance)
--   "gear" { }           every resident of the bases this player manages: is their profile copy frozen, or still an
--                        old one in the Creator's workman default; would a frozen copy of what they wear now come
--                        through the Creator's save the same (frozen without A-Life's seasonal dress, as the adoption
--                        freezes, then dressed again by A-Life's plan: a dry run through its own serializer, validator
--                        and plan; nothing is saved); still in the workman outfit though saved in the Creator (left as
--                        they are: restyle them by hand); their own weapons. And does A-Life rebuild a saved weapon with
--                        its condition (ShellState.createItem, what goes into a weapon store)
function S.wakeReport(player)
    local R, B = J.Residents, J.BaseAreas
    if R == nil or B == nil or type(R.wakeCheck) ~= "function" or type(R.residents) ~= "function" then return { unavailable = true } end
    local P = ProjectALife and ProjectALife.Population
    local reach = type(P) == "table" and tonumber(P.spawnDistance) or 60
    local key = J.playerKey(player)
    local faction = type(B.factionName) == "function" and B.factionName(player) or nil
    local players = type(R.playerPositions) == "function" and R.playerPositions() or {}
    local now, out = J.nowMs(), { reach = reach, list = {} }
    for _, base in ipairs(B.basesFor(key, faction, J.isAdminPlayer(player))) do
        for _, record in ipairs(R.residents(base.id)) do
            if record.lifecycle == "dormant" then
                local ok, yes, why = pcall(R.wakeCheck, record, now)
                local x, y = J.xy(record.worldPosition)
                local nearest
                for _, p in ipairs(players) do
                    if x ~= nil then
                        local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
                        if nearest == nil or d < nearest then nearest = d end
                    end
                end
                out.list[#out.list + 1] = { name = J.nameOf(record, record.uid), uid = record.uid, base = tostring(base.name),
                    x = x and math.floor(x) or nil, y = y and math.floor(y) or nil, wake = ok and yes == true,
                    why = ok and why or "error", text = ok and R.wakeText(why) or ("error: " .. tostring(yes)),
                    nearest = nearest and math.floor(nearest + 0.5) or nil }
            end
        end
    end
    return out
end

local TEST_ID = "jimmy_selftest_copy"
local function clothesOf(plan)
    local parts = {}
    for _, e in ipairs(type(plan) == "table" and type(plan.clothing) == "table" and plan.clothing or {}) do
        parts[#parts + 1] = tostring(e.slot) .. "=" .. tostring(e.itemType) .. "@" .. tostring(e.tint or "")
    end
    return table.concat(parts, ",")
end

function S.gearReport(player)
    local R, B, Armory = J.Residents, J.BaseAreas, J.ArmoryService
    local A = R and R.adoption
    local custom, catalog = ProjectALife and ProjectALife.CustomProfiles, ProjectALife and ProjectALife.Catalog
    if A == nil or Armory == nil or custom == nil or catalog == nil or type(catalog.current) ~= "table"
            or type(custom.validate) ~= "function" or type(custom.serializeProfiles) ~= "function" then return { unavailable = true } end
    local out = { list = {} }
    local state = ProjectALife.ShellState
    if state and type(state.createItem) == "function" then
        local ok, item = pcall(state.createItem, { type = "Base.Pistol", condition = 3 })
        local _, condition = J.call(ok and item or nil, "getCondition")
        out.createItem = tonumber(condition) or false
    end
    local key = J.playerKey(player)
    local faction = type(B.factionName) == "function" and B.factionName(player) or nil
    for _, base in ipairs(B.basesFor(key, faction, J.isAdminPlayer(player))) do
        for _, record in ipairs(R.residents(base.id)) do
            local resident = R.residentOf(record) or {}
            local mine = catalog.npc(record.profileId)
            local theirs = resident.originalProfile and catalog.npc(resident.originalProfile) or nil
            local row = { name = J.nameOf(record, record.uid), uid = record.uid,
                adopted = resident.originalProfile ~= nil and resident.originalProfile ~= record.profileId,
                frozen = resident.frozenCopy ~= nil and resident.frozenCopy == record.profileId,
                untouched = type(mine) == "table" and type(theirs) == "table" and A.untouched(mine, theirs) or false,
                workman = type(mine) == "table" and A.workmanOutfit(mine) or false,
                armed = Armory.armed(record), own = {} }
            for _, w in ipairs(Armory.ownWeapons(record)) do row.own[#row.own + 1] = w.type end
            local plan = type(mine) == "table" and Armory.plan(record) or nil
            local bare = plan and type(A.neutralPlan) == "function" and A.neutralPlan(record) or plan
            if plan and bare then   -- the dry run: under a test id, taken straight out of the catalog again; frozen from the
                -- plan without A-Life's seasonal dress (as the adoption freezes), dressed again for the season it plans
                local frozen = A.freeze(mine, bare, TEST_ID, record.factionId)
                local okV, parsed, why = pcall(custom.validate, custom.serializeProfiles({ frozen }), TEST_ID, false)
                if okV and type(parsed) == "table" and type(parsed[1]) == "table" then
                    local npcs = catalog.current.npcs
                    local held = npcs[TEST_ID]
                    npcs[TEST_ID] = parsed[1]
                    local after = Armory.plan(record, TEST_ID)
                    npcs[TEST_ID] = held
                    row.roundTrip = after ~= nil and clothesOf(after) == clothesOf(plan)
                        and tostring((after.weapons or {}).primary) == tostring((plan.weapons or {}).primary)
                    if not row.roundTrip then row.was, row.now = clothesOf(plan), after and clothesOf(after) or "no plan" end
                else
                    row.roundTrip, row.was, row.now = false, clothesOf(plan), "not valid: " .. tostring(why or parsed)
                end
            end
            out.list[#out.list + 1] = row
        end
    end
    return out
end

function S.answer(player, what, args)
    args = type(args) == "table" and args or {}
    local R, B = J.Residents, J.BaseAreas
    if what == "beds" then
        local out = {}
        local key = J.playerKey(player)
        local faction = B and type(B.factionName) == "function" and B.factionName(player) or nil
        for _, base in ipairs(B and B.basesFor(key, faction, J.isAdminPlayer(player)) or {}) do
            local quarters = 0
            for _, area in ipairs(B.areasOf(base.id)) do if area.role == "quarters" then quarters = quarters + 1 end end
            local okC, counted = pcall(R.countBeds, base.id)
            local okP, capacity = pcall(R.capacity, base)
            out[#out + 1] = { name = tostring(base.name), quarters = quarters, counted = okC and counted or nil,
                stored = base.beds, capacity = okP and capacity or nil, override = base.bedsOverride }
        end
        return out
    elseif what == "hostile" then
        local out, reg = {}, actors()
        local relations = ProjectALife and ProjectALife.Relations
        for _, uid in ipairs(type(args.uids) == "table" and args.uids or {}) do
            local record = reg and reg.read(uid)
            if record and relations and type(relations.hostileToPlayer) == "function" then
                local ok, hostile = pcall(relations.hostileToPlayer, record, player)
                local resident = R and R.residentOf(record)
                out[#out + 1] = { uid = uid, hostile = ok and hostile == true, resident = resident ~= nil,
                    member = resident ~= nil and R.isMember(resident.baseId, player) or false }
            end
        end
        return out
    elseif what == "standing" then
        local reg = actors()
        local record = reg and reg.read(args.uid)
        local svc = J.StandingService
        if record == nil or svc == nil then return {} end
        local ok, label = pcall(svc.labelFor, J.playerKey(player), record.factionId)
        return { faction = record.factionId, label = ok and label or nil }
    elseif what == "wake" then
        return S.wakeReport(player)
    elseif what == "gear" then
        return S.gearReport(player)
    elseif what == "kit" then   -- the rounds on each of these residents, as the faction page would report them (P.kit)
        local out, reg = {}, actors()
        local page = R and R.page
        for _, uid in ipairs(type(args.uids) == "table" and args.uids or {}) do
            local record = reg and reg.read(uid)
            if record and page and type(page.kit) == "function" then
                local kit = page.kit(record, J.worldHours(), true) or {}
                out[#out + 1] = { uid = uid, name = J.nameOf(record, tostring(uid)), src = kit.src, hand = kit.hand, loaded = kit.loaded,
                    reserve = kit.reserve, inf = kit.inf, ageMin = kit.ageMin }
            end
        end
        return out
    elseif what == "stock" then   -- each managed base's food and ammo rows, as its card would show them
        local out = {}
        local page = R and R.page
        local report = page and page.report(player) or { bases = {} }
        for _, b in ipairs(report.bases) do
            out[#out + 1] = { name = tostring(b.name), ammo = b.ammo, otherRounds = b.otherRounds, ammoStores = b.ammoStores, food = b.food,
                quarters = b.quartersStores == true or nil, quartersTiles = b.quartersTiles,
                ageH = type(b.ammo) == "table" and b.ammo[1] and b.ammo[1].ageH or nil }
        end
        return out
    end
    -- the release check's questions ("rc_*": Services/ReleaseCheckServer.lua)
    local RCS = J.ReleaseCheckServer
    if RCS ~= nil and type(RCS.answer) == "function" then return RCS.answer(player, what, args) end
    return nil
end

local function admin(player)
    if J.isAdminPlayer(player) then return true end
    J.notice(player, "IGUI_ALJ_AdminOnly")
    return false
end

J.command("selftest_snapshot", function(player, args)
    if admin(player) and type(args) == "table" then S.snapshot(args.uids, args.fresh == true) end
end)
J.command("selftest_set", function(player, args)
    if admin(player) and type(args) == "table" then S.set(args.uid, args.field, args.value) end
end)
J.command("selftest_query", function(player, args)
    if not admin(player) or type(args) ~= "table" then return end
    local ok, result = pcall(S.answer, player, args.what, args.args)
    J.reply(player, "selftest_reply", { id = args.id, result = ok and result or nil, error = not ok and tostring(result) or nil })
end)
J.command("selftest_restore", function(player)
    if admin(player) then S.restore() end
end)

return S
