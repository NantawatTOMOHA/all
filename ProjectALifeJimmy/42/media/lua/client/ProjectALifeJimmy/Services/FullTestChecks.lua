-- Full test stations (part 3): checks.
--   health  the self-test's health steps on the test base's residents (wounds, self-care, a medic walking over, needs,
--           grief, infection, falls, the undo), plus a medic walking into a room behind a shut door.
--   tags    hover lines never show a raw text key, residents' task lines, the run's News, and - last, it empties the
--           base - three deliberate hits on a resident: the crew leaves angry.
--   world   outposts made permanent, a war death recorded where it happened, and the admin commands for homes,
--           expeditions, sieges and growth (each SKIPs with the reason when the world has nothing to do it with).
--   mponly  one SKIP line for each part that only exists in multiplayer (or needs a save and reload, or hours away).
-- The framework is Services/FullTest.lua; shared helpers FullTestMoves.lua. Every number is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
require "ProjectALifeJimmy/Services/FullTestMoves"
require "ProjectALifeJimmy/Services/FullTestBase"
require "ProjectALifeJimmy/Services/FullTestPaths"
local J = ProjectALifeJimmy

local F = J.FullTest
local W, Mv, T = F.W, F.Mv, J.SelfTest

local Ck = F.checks or {}
F.checks = Ck
Ck.medicMs = 75000
Ck.medicWalkMs = 60000
Ck.warDeadOut = 60

local function R() return J.Residents end
local function S(ctx) return Mv.state(ctx) end

-- ---------------------------------------------------------------- health
-- The self-test's steps, by id, in this order (a renamed self-test step shows up as a SKIP, and fails the offline test).
Ck.healthIds = { "test NPCs", "residents friendly (here)", "residents friendly (server)", "standing", "beds", "hover tags",
    "modules run", "residents' routine", "wound recorded", "wound effects", "Medical Check window", "self-care", "medic comes",
    "needs moodles", "grief is sad", "infection stages", "fall wounds", "hazard watcher", "undo" }

-- PF-38 across a door: the patient waits in a room with its doors shut, a groupmate walks in to bandage them.
function Ck.medicRoom(ctx, avoid)
    local P, L = F.paths, ctx.ft.layout or {}
    for _, id in ipairs(L.roomOrder or {}) do
        local room = L.rooms[id]
        if room and room.z == 0 and id ~= avoid and (room.doors or 0) >= 1 and room.open then
            local doors = {}
            for _, d in ipairs(Mv.edgesOfRoom(L.doors, id, Mv.roomIdAt)) do if not d.exterior then doors[#doors + 1] = d end end
            local tile = P.roomTile(ctx, room)
            if #doors >= 1 and tile then return room, doors, tile end
        end
    end
    return nil
end

-- The patient's own dressings are taken just before the wound is sent and given back however the step ends (and by the
-- self-test's undo step, which runs next): carrying one, he bandaged himself before the helper was even registered (the
-- self-test's medic comes had the same race).
local function medicOver(ctx, st, detail)
    T.giveBackDressings(ctx)
    return st, detail
end

local function medicAcrossDoor()
    return { id = "medic across a door", needs = "injuries", timeoutMs = Ck.medicWalkMs + Ck.medicMs, timeoutStatus = "WARN",
        skipIf = function(ctx)
            if ctx.b == nil then return "needs a second NPC nearby" end
            if J.opt("Injuries_SelfCare", true) ~= true then return "Injuries_SelfCare is off" end
            if R() == nil or R().residentOf(W.record(ctx.b.uid)) == nil then return "the second NPC isn't a resident" end
        end,
        start = function(ctx)
            local s = S(ctx)
            local patient = ctx.b.uid
            local room, doors, tile = Ck.medicRoom(ctx)
            if room == nil then return "SKIP", "no ground-floor room with an inside door" end
            local post, why = Mv.postFor(ctx, patient, tile)
            if post == nil then return "SKIP", "couldn't send the patient there: " .. tostring(why) end
            W.snapshotOpenings(ctx, doors)
            for _, d in ipairs(doors) do W.setDoor(d, { open = false, locked = false }) end
            T.send(ctx.player, "selftest_snapshot", { uids = { patient } })
            s.mad = { patient = patient, room = room, tile = tile, phase = "going" }
        end,
        check = function(ctx, elapsed)
            local s = S(ctx)
            local m = s.mad
            local inj = J.Injuries
            if m.phase == "going" then
                if not Mv.at(m.patient, m.tile, 1.5, true) then
                    if elapsed > Ck.medicWalkMs then return "SKIP", Mv.name(m.patient) .. " never reached the room" end
                    return nil
                end
                m.part = T.freePart(m.patient, "leg_r")
                m.taken = #T.takeDressings(ctx, m.patient, W.shell(m.patient))
                T.send(ctx.player, "npcInjured", { uid = m.patient, part = m.part, kind = "deep", severity = 35 })
                m.phase, m.at = "wounded", elapsed
                return nil
            end
            local w = T.woundOn(m.patient, m.part, "deep")
            if m.phase == "wounded" then
                if w == nil then return nil end
                local x, y = W.pos(m.patient)
                local helper = x and inj.findHelper(m.patient, W.record(m.patient), x, y, J.aiUids()) or nil
                if helper == nil then return medicOver(ctx, "SKIP", "no groupmate with a bandage within " .. inj.care.helpRadius .. " tiles") end
                m.helper, m.tended0, m.outside = helper, inj.metrics.tended or 0, not F.paths.inRoom(helper.uid, m.room.id)
                inj.care.tending[helper.uid] = { patient = m.patient, shell = helper.shell, untilMs = J.nowMs() + math.max(inj.care.tendMs, 60000) }
                m.phase = "tending"
                return nil
            end
            if w == nil or not w.bandaged then return nil end
            local name = T.nameOf(m.helper.record)
            local took = (m.taken or 0) > 0 and ("; the patient's own " .. m.taken .. " dressing(s) were taken first and given back") or ""
            if (inj.metrics.tended or 0) > m.tended0 then
                return medicOver(ctx, "PASS", string.format("%s walked %s and bandaged %s%s", name, m.outside and "in through the shut door" or "over (already in the room)", Mv.name(m.patient), took))
            end
            return medicOver(ctx, "WARN", Mv.name(m.patient) .. " got bandaged, but not by " .. name .. took)
        end,
        onTimeout = function(ctx)
            T.giveBackDressings(ctx)
            local m = S(ctx).mad or {}
            return "not bandaged across the door (phase " .. tostring(m.phase) .. "): " .. (m.helper and ("helper " .. W.explain(m.helper.uid) .. "; ") or "") .. W.explain(m.patient)
        end }
end

local function healthSteps()
    local steps = {}
    steps[#steps + 1] = { id = "stand by the residents", needs = "residents", start = function(ctx)
        local spot = Mv.standAt(ctx, "E", 3)
        return "INFO", "you stand in the grounds" .. (spot and (" at " .. Mv.xyz(spot)) or " (no yard tile: stayed put)") .. ", within the self-test's 30 tiles of the residents"
    end }
    for _, id in ipairs(Ck.healthIds) do
        if id == "undo" then steps[#steps + 1] = medicAcrossDoor() end
        local over = { required = false }
        if id == "test NPCs" then over.sectionRequired = true end
        steps[#steps + 1] = F.selfTestStep(id, over)
    end
    return steps
end

F.station{ id = "health", nameKey = "IGUI_ALJ_FullTest_Station_Health", order = 40, part = 3, needs = { "base" }, residents = true, minutes = 7, player = "visible",
    build = function() return healthSteps() end }

-- ---------------------------------------------------------------- tags
-- A hover line with a raw key or Java placeholder in it.
function Ck.rawText(text)
    text = tostring(text or "")
    return string.find(text, "IGUI_", 1, true) ~= nil or string.find(text, "ContextMenu_", 1, true) ~= nil or string.find(text, "%$s") ~= nil
end

-- The News keys the stations that ran should have left (the News keeps the latest 30: older lines may be gone).
Ck.newsByStation = {
    base = { "IGUI_ALJ_News_Joined" },
    missions = { "IGUI_ALJ_News_MissionOut", "IGUI_ALJ_News_MissionBack" },
    traders = { "IGUI_ALJ_News_TraderArrived", "IGUI_ALJ_News_TraderLeft" },
    routines = { "IGUI_ALJ_Routine_Skipped" },
}
-- opts.traderArrived: a visit reached "waiting" this run (the News writes TraderArrived only then; a run where every
-- visit stayed off screen expected it and WARNed on the arrive failures a second time).
function Ck.newsExpected(ran, opts)
    local out, seen = {}, {}
    opts = type(opts) == "table" and opts or {}
    for _, id in ipairs({ "base", "routines", "missions", "traders" }) do
        if ran[id] then
            for _, k in ipairs(Ck.newsByStation[id]) do
                if not seen[k] and (k ~= "IGUI_ALJ_News_TraderArrived" or opts.traderArrived) then seen[k] = true out[#out + 1] = k end
            end
        end
    end
    return out
end

-- The residents and every other NPC on screen here (their hover lines).
function Ck.tagSubjects(ctx)
    local out, seen = {}, {}
    for _, r in ipairs(F.residents(ctx)) do if W.shell(r.uid) and not seen[r.uid] then seen[r.uid] = true out[#out + 1] = r.uid end end
    for _, uid in ipairs(J.aiUids()) do
        if #out >= 20 then break end
        if not seen[uid] and W.record(uid) ~= nil then seen[uid] = true out[#out + 1] = uid end
    end
    return out
end

local function tagsSteps()
    local steps = {}
    steps[#steps + 1] = { id = "intent tags", needs = "npc_intent", start = function(ctx)
        Mv.standAt(ctx, "E", 3)
        local errors, lines, n = {}, 0, 0
        for _, uid in ipairs(Ck.tagSubjects(ctx)) do
            n = n + 1
            for i, provider in ipairs(J.tagLines or {}) do
                local ok, line = pcall(provider, W.record(uid), ctx.player, W.shell(uid))
                if not ok then errors[#errors + 1] = "line " .. i .. ": " .. tostring(line)
                elseif type(line) == "table" and type(line.text) == "string" then
                    lines = lines + 1
                    if Ck.rawText(line.text) then errors[#errors + 1] = "raw text: " .. line.text end
                end
            end
        end
        if n == 0 then return "SKIP", "nobody on screen" end
        if #errors > 0 then return "FAIL", table.concat(errors, "; ") end
        return "PASS", lines .. " hover lines for " .. n .. " NPC(s), none with a raw key"
    end }

    steps[#steps + 1] = { id = "task line", needs = "residents", start = function(ctx)
        local tag = R() and R().taskTag
        if tag == nil then return "SKIP", "the task line isn't loaded" end
        local with, total = 0, 0
        for _, r in ipairs(F.residents(ctx)) do
            total = total + 1
            local ok, line = pcall(tag.line, W.record(r.uid), ctx.player, W.shell(r.uid))
            if ok and type(line) == "table" and type(line.text) == "string" and line.text ~= "" then with = with + 1 end
        end
        local okN, stranger = pcall(tag.line, { uid = "jimmy_fulltest_stranger", memory = {} }, ctx.player, nil)
        if total == 0 then return "SKIP", "no residents" end
        if okN and stranger ~= nil then return "FAIL", "a stranger got a task line" end
        if with == 0 then return "FAIL", "none of " .. total .. " residents has a task line" end
        return "PASS", with .. " of " .. total .. " residents show what they're doing; a stranger shows none"
    end }

    steps[#steps + 1] = { id = "the run's news", needs = "residents", start = function(ctx)
        local ran = {}
        for id in pairs(ctx.ft.times or {}) do if not (ctx.sectionFailed and ctx.sectionFailed[id]) then ran[id] = true end end
        if ctx.ft.attach then ran.base = nil end   -- (joined in an earlier run: may have scrolled off)
        local want = Ck.newsExpected(ran, { traderArrived = ctx.ft.traderArrived == true })
        local N = R().news
        local items = N.recent({ ctx.base }, 40)
        local have = {}
        for _, item in ipairs(items) do have[item.k] = true end
        local missing = {}
        for _, k in ipairs(want) do if not have[k] then missing[#missing + 1] = k end end
        if #want == 0 then return "SKIP", "no station that writes News ran" end
        if #missing > 0 then return "WARN", "missing " .. table.concat(missing, ", ") .. " (" .. #items .. " lines kept: the News keeps the latest " .. tostring(N.keep) .. ")" end
        return "PASS", #want .. " News lines from this run's stations are there (" .. #items .. " kept)"
    end }

    -- R19 (last: the base empties): three deliberate hits and the crew leaves, angry with you.
    steps[#steps + 1] = { id = "grievances", needs = "residents", start = function(ctx)
        local list = F.residents(ctx)
        if #list == 0 then return "SKIP", "no residents" end
        local victim = list[#list]
        local key = J.playerKey(ctx.player)
        local uids = {}
        for _, r in ipairs(list) do uids[#uids + 1] = r.uid end
        for _ = 1, R().grievance.limit do
            local ok, err = pcall(R().onHarmed, key, W.record(victim.uid) or victim, "attack", "deliberate")
            if not ok then return "FAIL", "onHarmed failed: " .. tostring(err) end
        end
        local left = #F.residents(ctx)
        local angry = 0
        for _, uid in ipairs(uids) do
            local r = W.record(uid)
            if r and type(r.memory.hostileToPlayerKeys) == "table" and r.memory.hostileToPlayerKeys[key] == true then angry = angry + 1 end
        end
        for _, uid in ipairs(uids) do W.purge(uid) end   -- (freed and hostile to you: gone at once)
        local detail = string.format("after %d hits on %s: %d resident(s) left, %d of %d freed holding a grudge (removed)", R().grievance.limit, T.nameOf(victim), left, angry, #uids)
        if ctx.ft.keep then
            F.removeTestBases(ctx.player, ctx.base.id)
            F.data().base = nil
            detail = detail .. "; the empty test base was removed (the next station builds a new one)"
        end
        if left == 0 and angry >= 1 then return "PASS", detail end
        return "FAIL", detail
    end }
    return steps
end

F.station{ id = "tags", nameKey = "IGUI_ALJ_FullTest_Station_Tags", order = 95, part = 3, needs = { "base" }, residents = true, minutes = 2, player = "visible",
    build = function() return tagsSteps() end }

-- ---------------------------------------------------------------- world
local function worldSteps()
    local steps = {}

    steps[#steps + 1] = { id = "outposts permanent", needs = "outposts", start = function()
        local reg = ProjectALife and ProjectALife.OutpostRegistry
        local O = J.Outposts
        if reg == nil or O == nil then return "SKIP", "no outpost registry here" end
        pcall(O.sweep)
        -- Permanent once manned; a site still waiting to be built or manned keeps A-Life's lifetime (a base's hidden
        -- site is Residents' own).
        local presets = ProjectALife.OutpostPresets
        local kept, waiting, wrong, fixed = 0, 0, {}, 0
        for _, site in ipairs(reg.list() or {}) do
            if site.state ~= "expired" and site.presetId ~= O.BASE_PRESET then
                local okP, preset = false, nil
                if presets and type(presets.get) == "function" then okP, preset = pcall(presets.get, site.presetId) end
                local life = tonumber(site.maxLifeHours) or 0
                if okP and type(preset) == "table" and preset.fixedSite == true then fixed = fixed + 1
                elseif O.manned(site) then
                    if life == O.PERMANENT_HOURS then kept = kept + 1
                    else wrong[#wrong + 1] = tostring(site.id) .. " (manned, " .. tostring(site.maxLifeHours) .. " h)" end
                elseif life < O.PERMANENT_HOURS then waiting = waiting + 1
                else wrong[#wrong + 1] = tostring(site.id) .. " (never manned, permanent)" end
            end
        end
        if #wrong > 0 then return "FAIL", "wrong lifetime: " .. table.concat(wrong, ", ") end
        -- A site is made permanent as its garrison lands, off A-Life's "outpost_garrisoned" event (only the real
        -- A-Life shows the hook took): without it a site waits for the 10-minute sweep on A-Life's lifetime.
        if J.enabled("outposts") and J.wrapped["outposts:ProjectALife.Telemetry.emit"] == nil then
            return "FAIL", "the garrison hook isn't on A-Life's Telemetry.emit (" .. tostring(J.status.outposts) .. "): a site manned in its last minutes would expire before the sweep"
        end
        if kept + waiting == 0 then return "SKIP", "no live outposts in this world yet" end
        return "PASS", kept .. " manned outpost(s) permanent, " .. waiting .. " not manned yet on A-Life's lifetime"
            .. (fixed > 0 and (", " .. fixed .. " fixed site(s) keep their own lifetime") or "")
    end }

    steps[#steps + 1] = { id = "war dead", needs = "war_dead", start = function(ctx)
        local WD = J.WarDead
        if WD == nil then return "SKIP", "war dead isn't loaded here" end
        local px, py = W.playerPos(ctx.player)
        if px == nil then return "SKIP", "no position" end
        local catalog = ProjectALife and ProjectALife.Catalog
        local faction
        for id in pairs(catalog and type(catalog.current) == "table" and catalog.current.factions or {}) do
            if type(id) == "string" and (faction == nil or id < faction) then faction = id end
        end
        local x, y = math.floor(px) + Ck.warDeadOut, math.floor(py)
        local pending = WD.data().pending
        J.emit("warDead", { x = x, y = y, factionId = faction, identitySeed = "jimmy_fulltest:" .. tostring(J.nowMs()), hours = J.worldHours(), squadName = "jimmy_fulltest" })
        local found = nil
        for i = #pending, 1, -1 do
            if pending[i].squadName == "jimmy_fulltest" then found = found or pending[i] table.remove(pending, i) end
        end
        if found == nil then return "FAIL", "the death wasn't recorded" end
        return "PASS", string.format("a %s death at %d,%d waits to be placed (%d,%d; taken back out: placing needs you 40-110 tiles away for game hours)",
            tostring(faction), x, y, found.x, found.y)
    end }

    steps[#steps + 1] = { id = "homes", needs = "homes", start = function(ctx)
        local reg = ProjectALife and ProjectALife.OutpostRegistry
        if reg == nil or J.commands.homes_found == nil then return "SKIP", "homes' admin command isn't here" end
        local before = #(reg.list() or {})
        local ok, err = pcall(J.commands.homes_found, ctx.player, {})
        if not ok then return "FAIL", "the command failed: " .. tostring(err) end
        local list = reg.list() or {}
        local after = #list
        if after > before then
            -- The new home isn't manned yet: Permanent outposts leaves it on a lifetime (0.4.6 made it permanent as it
            -- was created, and a home nobody came back to held its slots for good), and Homes asks A-Life's foundFixed
            -- for the longest its type gets (left to itself it gives the shortest, a holdout 24 h: gone before anyone
            -- came back, with the squad that moved in).
            local O, home = J.Outposts, list[after]
            local life = ""
            if type(home) == "table" then
                if O ~= nil and J.enabled("outposts") then pcall(O.sweep) end
                home = type(reg.read) == "function" and reg.read(home.id) or home
                local has = tonumber(home.maxLifeHours) or 0
                if O ~= nil and has >= O.PERMANENT_HOURS then
                    return "FAIL", tostring(home.id) .. " was made permanent before it was manned (" .. tostring(home.maxLifeHours) .. " h)"
                end
                local presets = ProjectALife.OutpostPresets
                local okP, preset = false, nil
                if presets and type(presets.get) == "function" then okP, preset = pcall(presets.get, home.presetId) end
                local want = J.Homes ~= nil and okP and J.Homes.homeLife(preset) or nil
                if want ~= nil and has ~= want then
                    return "FAIL", string.format("%s (%s) has a lifetime of %s h, not its type's longest (%s h): A-Life didn't take the lifetime Homes asked for",
                        tostring(home.id), tostring(home.presetId), tostring(home.maxLifeHours), tostring(want))
                end
                life = "; its type's longest lifetime (" .. tostring(home.maxLifeHours) .. " h) until it is manned"
            end
            return "PASS", "an off-screen squad founded a home near you (" .. before .. " -> " .. after .. " outposts; it stays: a throwaway save)" .. life
        end
        return "SKIP", "no squad could found a home here (no off-screen squad of a home-holding faction, or no spot): see the note on screen"
    end }

    steps[#steps + 1] = { id = "expeditions", needs = "expeditions", start = function(ctx)
        local E = J.Expeditions
        if E == nil or J.commands.expeditions_send == nil then return "SKIP", "expeditions' admin command isn't here" end
        local before = tonumber(E.metrics.left) or 0
        local ok, err = pcall(J.commands.expeditions_send, ctx.player, {})
        if not ok then return "FAIL", "the command failed: " .. tostring(err) end
        if (tonumber(E.metrics.left) or 0) > before then
            pcall(J.commands.expeditions_recall, ctx.player, {})
            return "PASS", "an expedition left the nearest outpost (called back again)"
        end
        return "SKIP", "no expedition could leave (no outpost, or not enough of its people off screen): see the note on screen"
    end }

    steps[#steps + 1] = { id = "sieges", needs = "sieges", start = function(ctx)
        local Sg = J.Sieges
        if Sg == nil or J.commands.sieges_now == nil then return "SKIP", "sieges' admin command isn't here" end
        local before = tonumber(Sg.metrics.sieges) or 0
        local ok, err = pcall(J.commands.sieges_now, ctx.player, {})
        if not ok then return "FAIL", "the command failed: " .. tostring(err) end
        if (tonumber(Sg.metrics.sieges) or 0) > before then return "PASS", string.format("a siege was fought (held %d, broken %d so far)", Sg.metrics.held or 0, Sg.metrics.broken or 0) end
        return "SKIP", "no siege (no outpost, no off-screen attacker, or its defenders are on screen): see the note on screen"
    end }

    steps[#steps + 1] = { id = "growth", needs = "growth", start = function(ctx)
        local G = J.Growth
        if G == nil or J.commands.growth_grow == nil then return "SKIP", "growth's admin command isn't here" end
        local before = tonumber(G.metrics.grown) or 0
        local ok, err = pcall(J.commands.growth_grow, ctx.player, {})
        if not ok then return "FAIL", "the command failed: " .. tostring(err) end
        if (tonumber(G.metrics.grown) or 0) > before then return "PASS", "the nearest outpost grew a stage" end
        return "SKIP", "nothing grew (no outpost near, or nothing to add): see the note on screen"
    end }

    return steps
end

F.station{ id = "world", nameKey = "IGUI_ALJ_FullTest_Station_World", order = 97, part = 3, minutes = 5, player = "visible",
    build = function() return worldSteps() end }

-- ---------------------------------------------------------------- multiplayer only (and other things a test run can't do)
Ck.mpOnly = {
    { "mp_relay", "multiplayer only: our fields travel to the machine running the NPC" },
    { "handoff", "multiplayer only: NPCs handed between players' games" },
    { "blame: avenger", "multiplayer only: blame retargets an avenger to the real killer" },
    { "standing: faction pool", "multiplayer only: a vanilla faction's members share standing (test-plan 6g.3)" },
    { "captives obey the faction", "multiplayer only: J.sameSide (single player has no factions)" },
    { "faction-owned bases", "multiplayer only: canManage is always true in single player (routine owner checks too)" },
    { "safety system", "multiplayer only: NpcSafety through the server's SafetySystem" },
    { "snap skip", "multiplayer only: a client-owned shell is never snapped by the server" },
    { "weapon swap off screen", "multiplayer only: a server waits until the resident is off screen" },
    { "grudge merge", "multiplayer only: Grudges' merge suppression" },
    { "ownershipLossReads", "multiplayer only: the Executor's tuning" },
    { "dedicated trader distance", "multiplayer only: a dedicated server places traders by distance alone" },
    { "horde relations on a server", "multiplayer only: ZombieBites never loads HordeRelations on a dedicated server" },
    { "self-test server queries", "multiplayer only: the self-test asks the server over the network" },
    { "captives reply", "multiplayer only: Intimidation's 'captives' reply to the client" },
    { "rumors about another player", "multiplayer only: a rumor pinned on someone else" },
    { "crew standing sync", "multiplayer only: CrewStanding's table sent to clients" },
    { "persistence", "needs a quit and reload (test-plan 6i.7)" },
    { "donations", "needs game hours 40+ tiles from an outpost you gave to (test-plan 6f.1)" },
    { "rumors", "needs a reported deed and game hours for it to spread (test-plan 6f.4)" },
    { "memory lines", "needs a reported deed, then talking to that faction (test-plan 6f.4)" },
    { "staged boarding", "needs an outpost fortified off screen (test-plan 6b.5)" },
    { "blame: theft", "needs stealing from an outpost's crate while standing in it" },
    { "promotion", "needs talking to (or fighting) an encounter crew (test-plan 6)" },
    { "ruins", "needs an outpost to fall to sieges (test-plan 6e.3)" },
}

local function mponlySteps()
    local steps = {}
    for _, e in ipairs(Ck.mpOnly) do
        local why = e[2]
        steps[#steps + 1] = { id = e[1], start = function() return "SKIP", why end }
    end
    return steps
end

F.station{ id = "mponly", nameKey = "IGUI_ALJ_FullTest_Station_MpOnly", order = 98, part = 3, minutes = 0, player = "visible",
    build = function() return mponlySteps() end }

return Ck
