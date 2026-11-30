-- Mercy: letting someone go who surrendered to you has consequences, depending on how you
-- treated them (Intimidation reports it: "captiveReleased"; on A-Life 1.4 its own hold-ups too, Holdups14.lua).
--   kind      (not disarmed, robbed or hurt)  grateful 55, a friend 25, nothing 20 (percent)
--   disarmed  (only)                          grateful 35, warned 20, nothing 45
--   harsh     (robbed or hurt)                warned 45, revenge 30, nothing 25
-- What it means, once they get home (off screen, 40 tiles off, or half a game hour later):
--   grateful  their crew +12, their faction +4
--   friend    their crew +60 (enough to invite them to your base) and a word to you
--   warned    they tell everyone: their crew -15, their faction -6
--   revenge   their squad swears revenge the A-Life way (a squad comes after you 2-3 days
--             later); a crew without a squad holds a grudge instead
-- Meeting them again (a game day on, within 10 tiles) they say something, once; the grateful
-- give you something from their pockets (or a tin of beans).
-- Killing someone who had surrendered to you: -30 with their faction on top of the kill, and
-- their squad swears revenge.
-- A-Life 1.3.14 forgives any revenge unless the faction is hostile to you (Revenge.owed), which
-- theirs almost never is: a revenge Mercy swears is marked (their faction and you) and stands
-- for 7 game days from when A-Life takes it, and its squad comes for you with a grudge (A-Life's
-- revenge squads only chase someone they're hostile to).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local M = { KEY = "ProjectALifeJimmy.Mercy", homeTiles = 40, homeHours = 0.5, meetAfterHours = 24, meetTiles = 10,
    forgetHours = 24 * 14, executed = -30, markHours = 24 * 7,
    points = { grateful = { group = 12, faction = 4 }, friend = { group = 60, faction = 6 }, warned = { group = -15, faction = -6 } },
    odds = { kind = { friend = 25, grateful = 55 }, disarmed = { grateful = 35, warned = 20 }, harsh = { warned = 45, revenge = 30 } },
    gifts = { "Base.TinnedBeans", "Base.Bandage" },
    -- What they say when you meet again (Translate/EN: IGUI_ALJ_Mercy_*_1..n), read when said.
    lineKeys = { grateful = "IGUI_ALJ_Mercy_Grateful", friend = "IGUI_ALJ_Mercy_Friend", warned = "IGUI_ALJ_Mercy_Warned",
        revenge = "IGUI_ALJ_Mercy_Revenge" },
    metrics = { released = 0, delivered = 0, revenge = 0, met = 0, executed = 0, kept = 0 } }
M.lines = setmetatable({}, { __index = function(_, k) local key = M.lineKeys[k] return key and J.lines(key) or nil end })
J.Mercy = M

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

function M.data()
    local d = ModData ~= nil and ModData.getOrCreate(M.KEY) or (M.memory or {})
    M.memory = d
    d.list = type(d.list) == "table" and d.list or {}
    d.marks = type(d.marks) == "table" and d.marks or {}   -- "factionId|key" -> game hour the mark runs out
    return d
end

-- Revenge Mercy swore stands (A-Life's Revenge.owed) while its mark lasts: markHours from the swearing, kept while
-- A-Life's tally still waits (M.tick).
local function markKey(factionId, key) return tostring(factionId) .. "|" .. tostring(key) end

function M.mark(factionId, key, hours)
    if factionId == nil or key == nil then return false end
    M.data().marks[markKey(factionId, key)] = (tonumber(hours) or J.worldHours()) + M.markHours
    return true
end

function M.marked(factionId, key, hours)
    if factionId == nil or key == nil then return false end
    local untilHours = tonumber(M.data().marks[markKey(factionId, key)])
    return untilHours ~= nil and (tonumber(hours) or J.worldHours()) < untilHours
end

-- An admin's grudge reset (Grudges) clears these players' marks too: their revenge is A-Life's to forgive again.
function M.unmark(keys)
    local drop = {}
    for _, key in ipairs(type(keys) == "table" and keys or {}) do drop["|" .. tostring(key)] = true end
    local marks, n = M.data().marks, 0
    for k in pairs(marks) do
        local bar = string.find(k, "|", 1, true)
        if bar ~= nil and drop[string.sub(k, bar)] then marks[k] = nil n = n + 1 end
    end
    return n
end

function M.treatmentOf(event)
    if event.robbed or event.hurt then return "harsh" end
    if event.disarmed then return "disarmed" end
    return "kind"
end

-- The outcome for a treatment, from a roll of 1-100.
function M.outcomeFor(treatment, roll)
    local odds, total = M.odds[treatment] or {}, 0
    for _, name in ipairs({ "friend", "grateful", "warned", "revenge" }) do
        if odds[name] then
            total = total + odds[name]
            if roll <= total then return name end
        end
    end
    return "nothing"
end

local function roll100()
    if type(ZombRand) == "function" then
        local ok, n = pcall(ZombRand, 100)
        if ok and tonumber(n) then return n + 1 end
    end
    return math.random(1, 100)
end

function M.onReleased(event, roll)
    if not J.enabled("mercy") or type(event) ~= "table" or event.uid == nil or event.key == nil then return nil end
    local treatment = M.treatmentOf(event)
    local outcome = M.outcomeFor(treatment, roll or roll100())
    M.metrics.released = M.metrics.released + 1
    M.data().list[event.uid] = { uid = event.uid, key = event.key, factionId = event.factionId, groupId = event.groupId,
        squadId = event.squadId, name = event.name, treatment = treatment, outcome = outcome, x = event.x, y = event.y,
        atHours = J.worldHours() }
    J.log(string.format("mercy: %s let %s go (%s): %s", tostring(event.key), tostring(event.uid), treatment, outcome))
    return outcome
end

-- Back with their people?
function M.home(entry, record, hours)
    if record == nil or record.lifecycle == "dead" then return false end
    if record.lifecycle == "dormant" then return true end
    if hours - (tonumber(entry.atHours) or hours) >= M.homeHours then return true end
    local x, y = J.xy(record.worldPosition)
    return x ~= nil and tonumber(entry.x) ~= nil and (x - entry.x) ^ 2 + (y - entry.y) ^ 2 >= M.homeTiles ^ 2
end

local function playerOf(key)
    local player
    if type(getPlayerFromUsername) == "function" and J.isMultiplayer() then player = getPlayerFromUsername(key) end
    if player == nil and not J.isMultiplayer() and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(0) end
    return player
end

local function tell(key, textKey, ...)
    local player = playerOf(key)
    if player == nil then return false end
    J.notice(player, textKey, ...)
    return true
end

-- Their squad (or crew) swears revenge on key.
function M.swear(entry, record, count)
    local revenge = ProjectALife and ProjectALife.Revenge
    local squadId = entry.squadId or (record and type(record.memory) == "table" and record.memory.squadId) or nil
    if revenge ~= nil and type(revenge.tallies) == "table" and squadId ~= nil then
        local tally = revenge.tallies[squadId] or { count = 0 }
        tally.count = (tonumber(tally.count) or 0) + (count or 1)
        tally.playerKey = entry.key
        tally.x, tally.y = entry.x, entry.y
        revenge.tallies[squadId] = tally
        local factionId = entry.factionId or (type(record) == "table" and record.factionId or nil)
        if M.mark(factionId, entry.key) then tally.jimmyMercy = { factionId = factionId, key = entry.key } end
        M.metrics.revenge = M.metrics.revenge + 1
        return "squad"
    end
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return nil end
    local crew = {}
    pcall(reg.each, function(r)
        local m = type(r.memory) == "table" and r.memory or {}
        if r.lifecycle ~= "dead" and (r.uid == entry.uid or (entry.groupId ~= nil and m.groupId == entry.groupId)) then crew[#crew + 1] = r end
    end)
    for _, r in ipairs(crew) do
        reg.update(r.uid, r.revision, function(x)
            x.memory.hostileToPlayerKeys = type(x.memory.hostileToPlayerKeys) == "table" and x.memory.hostileToPlayerKeys or {}
            x.memory.hostileToPlayerKeys[entry.key] = true
        end)
    end
    return #crew > 0 and "grudge" or nil
end

function M.deliver(entry, record)
    local outcome = entry.outcome
    local p = M.points[outcome]
    if p then
        J.emit("standingDeed", { key = entry.key, factionId = entry.factionId, points = p.faction, groupId = entry.groupId,
            groupPoints = entry.groupId and p.group or nil, kind = "word from someone you let go (" .. outcome .. ")", x = entry.x, y = entry.y })
    end
    if outcome == "friend" then
        -- (A-Life 1.4 mystery mode: still a stranger to them, no name: J.STRANGER)
        local player = playerOf(entry.key)
        local stranger = record ~= nil and player ~= nil and J.strangerTo(record, player)
        tell(entry.key, "IGUI_ALJ_Mercy_WordCameBack", stranger and J.STRANGER or tostring(entry.name or J.t("IGUI_ALJ_Mercy_Someone")))
    elseif outcome == "revenge" then
        M.swear(entry, record, 1)
    end
    entry.delivered = true
    M.metrics.delivered = M.metrics.delivered + 1
    J.log(string.format("mercy: %s's release of %s came to: %s", tostring(entry.key), tostring(entry.uid), tostring(outcome)))
end

local function playersWithKeys()
    local out, list = {}, {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do list[#list + 1] = players:get(i) end
    if #list == 0 and type(getSpecificPlayer) == "function" then list[1] = getSpecificPlayer(0) end
    for _, p in ipairs(list) do
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        local key = p ~= nil and J.playerKey(p) or nil
        if key and tonumber(x) then out[#out + 1] = { key = key, x = x, y = y, player = p } end
    end
    return out
end
M.playersWithKeys = playersWithKeys

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    if type(binding) == "table" and binding.shell ~= nil then return binding.shell end
    local speech = ProjectALife and ProjectALife.Speech
    if speech and type(speech.findShell) == "function" then
        local ok, shell = pcall(speech.findShell, uid)
        if ok then return shell end
    end
    return nil
end

local function gift(record, x, y)
    local state = type(record.memory) == "table" and type(record.memory.shellState) == "table" and record.memory.shellState or {}
    local carried = type(state.carried) == "table" and state.carried or {}
    local fullType = type(carried[1]) == "table" and carried[1].type or M.gifts[(math.floor(J.worldHours()) % #M.gifts) + 1]
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), 0)
    if square == nil then return nil end
    J.call(square, "AddWorldInventoryItem", fullType, 0.5, 0.5, 0)
    return fullType
end

-- Down on the ground? A-Life 1.4 keeps a badly hurt NPC down to bleed out, or for its rescue and questioning: its
-- bleed-out stamp (ProjectALifeBleedOutAtMs) or its downed time (ProjectALifeDownedUntilMs, still to come) on their
-- body. Speech refuses a downed NPC's lines, so a meeting then would leave a gift with nothing said. Only on 1.4.
function M.downed(uid, now)
    local shell = shellOf(uid)
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" then return false end
    if data.ProjectALifeBleedOutAtMs ~= nil then return true end
    return (tonumber(now) or J.nowMs()) < (tonumber(data.ProjectALifeDownedUntilMs) or 0)
end

-- Running into them again, a day on: a line (and a gift from the grateful), once. Not while they're down (M.downed).
function M.meet(entry, record, players)
    if entry.met or not entry.delivered or record == nil or record.lifecycle ~= "active" then return false end
    if M.downed(entry.uid) then return false end
    if J.worldHours() - (tonumber(entry.atHours) or 0) < M.meetAfterHours then return false end
    local x, y = J.xy(record.worldPosition)
    local shell = shellOf(entry.uid)
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    if tonumber(sx) then x, y = sx, sy end
    if x == nil then return false end
    for _, p in ipairs(players) do
        if p.key == entry.key and (p.x - x) ^ 2 + (p.y - y) ^ 2 <= M.meetTiles ^ 2 then
            local lines = M.lines[entry.outcome]
            if lines == nil then entry.met = true return false end
            local speech = ProjectALife and ProjectALife.Speech
            local text = lines[(math.floor(J.worldHours()) % #lines) + 1]
            if shell ~= nil and speech ~= nil and type(speech.say) == "function" then pcall(speech.say, shell, text, { earshot = 15 }) end
            if entry.outcome == "grateful" then gift(record, x, y) end
            entry.met = true
            M.metrics.met = M.metrics.met + 1
            return true
        end
    end
    return false
end

function M.tick(hours)
    if not J.enabled("mercy") then return end
    local reg = actors()
    if reg == nil then return end
    local players = nil
    local list = M.data().list
    local marks = M.data().marks
    -- A tally A-Life hasn't taken yet keeps its mark: it waits for the squad to go off screen (one off screen already
    -- when it was sworn: its next render), and the week is for the contract from then.
    local revenge = ProjectALife and ProjectALife.Revenge
    for _, tally in pairs(revenge ~= nil and type(revenge.tallies) == "table" and revenge.tallies or {}) do
        local sworn = type(tally) == "table" and tally.jimmyMercy or nil
        if type(sworn) == "table" and sworn.key == tally.playerKey then
            local k = markKey(sworn.factionId, sworn.key)
            marks[k] = math.max(tonumber(marks[k]) or 0, hours + M.markHours)
        end
    end
    for k, untilHours in pairs(marks) do
        if tonumber(untilHours) == nil or hours >= untilHours then marks[k] = nil end
    end
    for uid, entry in pairs(list) do
        local record = reg.read(uid)
        if record == nil or record.lifecycle == "dead" or hours - (tonumber(entry.atHours) or hours) > M.forgetHours
                or (entry.delivered and (entry.met or M.lines[entry.outcome] == nil)) then
            list[uid] = nil
        elseif not entry.delivered then
            if entry.outcome == "nothing" then entry.delivered = true
            elseif M.home(entry, record, hours) and not M.downed(uid) then M.deliver(entry, record) end   -- (down: not home yet)
        else
            players = players or playersWithKeys()
            M.meet(entry, record, players)
        end
    end
end

-- Killing someone who'd surrendered to you.
function M.onDied(actor, kind, key)
    if not J.enabled("mercy") or kind ~= "player" or key == nil or type(actor) ~= "table" then return false end
    local s = type(actor.memory) == "table" and actor.memory.jimmySurrender or nil
    if type(s) ~= "table" or not J.sameSide(s.by, key) then return false end
    return M.execution(actor, key)
end

-- (A-Life 1.4's own captives come as "captiveKilled": Holdups14.lua knows who held them.)
function M.execution(actor, key)
    if not J.enabled("mercy") or key == nil or type(actor) ~= "table" or actor.uid == nil then return false end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local x, y = J.xy(actor.worldPosition)
    J.emit("standingDeed", { key = key, factionId = actor.factionId, points = M.executed, kind = "killed someone who had surrendered",
        x = x, y = y })
    M.swear({ key = key, uid = actor.uid, squadId = memory.squadId, groupId = memory.groupId, x = x, y = y }, actor, 2)
    M.data().list[actor.uid] = nil
    M.metrics.executed = M.metrics.executed + 1
    J.log(string.format("mercy: %s killed %s after they surrendered", tostring(key), tostring(actor.uid)))
    return true
end

J.on("captiveReleased", function(event) M.onReleased(event) end)

J.on("actorDied", function(e) if e then M.onDied(e.actor, e.kind, e.key) end end)
J.on("captiveKilled", function(e) if type(e) == "table" then M.execution(e.actor, e.key) end end)

J.on("grudgesCleared", function(e) if type(e) == "table" then M.unmark(e.keys) end end)

J.feature{
    id = "mercy", option = "Mercy_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { mercy_released = delta("mercy_released", M.metrics.released), mercy_revenge = delta("mercy_revenge", M.metrics.revenge),
            mercy_executed = delta("mercy_executed", M.metrics.executed), mercy_revenge_kept = delta("mercy_revenge_kept", M.metrics.kept) }
    end,
    install = function()
        -- A-Life 1.3.14 forgives a sworn revenge unless the faction is hostile to the player: when the squad goes off
        -- screen (Revenge.onReleased drops the tally) and on every tick while it's sworn. Ours stands while marked.
        J.wrap("mercy", "ProjectALife.Revenge", "owed", function(original)
            return function(factionId, playerKey, ...)
                if J.enabled("mercy") and M.marked(factionId, playerKey) then
                    M.metrics.kept = M.metrics.kept + 1
                    return true
                end
                return original(factionId, playerKey, ...)
            end
        end)
        -- And the squad hunts you when it comes: A-Life's revenge squads only chase a target they're hostile to
        -- (Programs.grudgeStands asks Relations.hostileToPlayer), which their faction isn't. Each member gets a grudge
        -- against you as it's rendered (server), which A-Life carries to the machine running them.
        J.wrap("mercy", "ProjectALife.RenderProtocol", "memoryFor", function(original)
            return function(squad, ...)
                local memory = original(squad, ...)
                if J.enabled("mercy") then
                    local key = J.revengeTarget(squad)
                    if key ~= nil and M.marked(squad.factionId, key) then J.grudge(memory, key) end
                end
                return memory
            end
        end)
    end,
}

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() then return end
        local ok, err = pcall(M.tick, J.worldHours())
        if not ok then J.log("mercy tick failed: " .. tostring(err)) end
    end)
end

return M
