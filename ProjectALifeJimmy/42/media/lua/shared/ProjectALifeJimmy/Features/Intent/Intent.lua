-- What an NPC is up to: a line on the hover tag ("Keeping their distance from you", "Attacking you",
-- "Protecting you", "Checking out a noise"), and a spoken line when they change course (backing off,
-- deciding it's on after all, stepping in for someone). So a skull-tagged NPC who isn't attacking says why.
--   A-Life's own record says most of it: activity / intent (combat, scavenging, investigate_sound...) and
--   memory.combatTargetKind / combatTargetPlayerKey.
--   What A-Life doesn't know, we keep in memory.jimmyIntent = { kind = keep_away | defending, target, why,
--   name, h }: written on the machine running the NPC (Discretion and Defenders tell us through events),
--   sent to the server with its reports (Relay.clientKeys) and on to other players (Relay.keys).
-- Sandbox: NpcTags_Intent (the tag line), Intent_Lines (the spoken lines).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local I = { writeMs = 1500, freshHours = 0.1, keepMs = 3000,
    voice = { earshot = 20, cooldownMs = 45000 },
    keepAway = {}, defends = {}, decided = {}, holding = {}, rallying = {}, current = {}, written = {}, writtenAt = {}, spokeAt = {},
    colors = { danger = { 1, 0.35, 0.3 }, wary = { 1, 0.8, 0.35 }, friend = { 0.55, 0.95, 0.55 }, busy = { 0.8, 0.8, 0.85 } },
    metrics = { written = 0, spoken = 0 } }
J.Intent = I

-- A-Life's intents worth showing (anything else: nothing).
I.intentKeys = {
    robbery_hold = "IGUI_ALJ_Intent_HoldingUp", panic_freeze = "IGUI_ALJ_Intent_Panicking",
    investigate_sound = "IGUI_ALJ_Intent_Noise", investigate_clue = "IGUI_ALJ_Intent_Searching",
    search_last_known = "IGUI_ALJ_Intent_Searching", search_building = "IGUI_ALJ_Intent_Searching",
    alerted = "IGUI_ALJ_Intent_Alert", treat_groupmate = "IGUI_ALJ_Intent_Treating", dress_wounds = "IGUI_ALJ_Intent_Dressing",
}
I.activityKeys = { fleeing = "IGUI_ALJ_Intent_Fleeing", scavenging = "IGUI_ALJ_Intent_Scavenging", warning = "IGUI_ALJ_Intent_Warning" }
-- Spoken lines by why they back off.
I.keepAwayLines = { odds = "IGUI_ALJ_IntentLine_KeepAway", too_loud = "IGUI_ALJ_IntentLine_TooLoud", low_ammo = "IGUI_ALJ_IntentLine_LowAmmo" }

local function enabled() return J.enabled("npc_intent") end

-- Our fields straight, or from the old relay copy (J.relayCopy) on a record not cleaned yet.
local function field(memory, key)
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end
I.field = field

J.on("npcKeepAway", function(uid, target, why, untilMs) I.keepAway[uid] = { target = target, why = why, untilMs = untilMs } end)
J.on("npcDefends", function(uid, target, name) I.defends[uid] = { target = target, name = name, untilMs = J.nowMs() + I.keepMs } end)
J.on("npcFightDecided", function(uid, target)
    I.decided[uid] = { target = target, atMs = J.nowMs() }
    I.keepAway[uid], I.holding[uid] = nil, nil
end)
J.on("npcHoldsForHelp", function(uid, why, untilMs) I.holding[uid] = { why = why, untilMs = untilMs } end)
J.on("npcRallying", function(uid, untilMs) I.rallying[uid] = { untilMs = untilMs } end)

-- ---------------------------------------------------------------- the machine running the NPC
-- Our part of what they're doing now (nil: nothing of ours).
function I.compute(uid, now)
    local ka = I.keepAway[uid]
    if ka and now < (tonumber(ka.untilMs) or 0) then return { kind = "keep_away", target = ka.target, why = ka.why } end
    local hold = I.holding[uid]
    if hold and now < (tonumber(hold.untilMs) or 0) then return { kind = "holding", why = hold.why } end
    local rally = I.rallying[uid]
    if rally and now < (tonumber(rally.untilMs) or 0) then return { kind = "rallying" } end
    local df = I.defends[uid]
    if df and now < df.untilMs then
        local decisions = ProjectALife and ProjectALife.DecisionLoop
        local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
        if type(state) == "table" and state.kind == "combat" and state.threatKind ~= "zombie" and state.threatKind ~= "player" then
            return { kind = "defending", target = df.target, name = df.name }
        end
    end
    return nil
end

local function same(a, b)
    if a == nil or b == nil then return a == b end
    return a.kind == b.kind and a.target == b.target
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

local function playerNear(shell, radius)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if not tonumber(x) then return false end
    local players = {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(online, "size")
    if okSize and (tonumber(size) or 0) > 0 then for i = 0, size - 1 do players[#players + 1] = online:get(i) end end
    for i = 0, 3 do
        local p = type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil
        if p ~= nil then players[#players + 1] = p end
    end
    for _, p in ipairs(players) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if tonumber(px) and (px - x) ^ 2 + (py - y) ^ 2 <= radius * radius then return true end
    end
    return false
end

-- The line for a change of course (a translation key prefix), or nil.
function I.lineFor(old, new, record, now)
    if new ~= nil and new.kind == "keep_away" and (old == nil or old.kind ~= "keep_away") then
        return I.keepAwayLines[new.why] or I.keepAwayLines.odds
    end
    if new ~= nil and new.kind == "defending" and (old == nil or old.kind ~= "defending") then
        local resident = type(record.memory) == "table" and type(record.memory.jimmyResident) == "table"
        return resident and "IGUI_ALJ_IntentLine_DefendHome" or "IGUI_ALJ_IntentLine_Defend"
    end
    if new ~= nil and new.kind == "holding" and (old == nil or old.kind ~= "holding") then return "IGUI_ALJ_IntentLine_CallHelp" end
    if new ~= nil and new.kind == "rallying" and (old == nil or old.kind ~= "rallying") then return "IGUI_ALJ_IntentLine_Rally" end
    local decided = I.decided[record.uid]
    if old ~= nil and decided and now - decided.atMs < I.keepMs then
        if old.kind == "keep_away" then return "IGUI_ALJ_IntentLine_Changed" end
        if old.kind == "holding" then return "IGUI_ALJ_IntentLine_Together" end
    end
    return nil
end

function I.speak(uid, record, shell, prefix, now)
    if prefix == nil or J.opt("Intent_Lines", true) ~= true then return false end
    if now - (I.spokeAt[uid] or -math.huge) < I.voice.cooldownMs then return false end
    if type(record.memory) == "table" and type(record.memory.jimmySurrender) == "table" then return false end
    if not playerNear(shell, I.voice.earshot) then return false end
    local lines = J.lines(prefix)
    local speech = ProjectALife and ProjectALife.Speech
    if #lines == 0 or speech == nil or type(speech.say) ~= "function" then return false end
    I.spokeAt[uid] = now
    pcall(speech.say, shell, lines[ZombRand and ZombRand(#lines) + 1 or 1], { earshot = I.voice.earshot })
    I.metrics.spoken = I.metrics.spoken + 1
    return true
end

-- Store it in the record (only on a change, at most every writeMs) so the server and other players see it.
function I.write(uid, intent, now)
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if registry == nil or type(registry.updateTransient) ~= "function" then return false end
    if same(I.written[uid], intent) then return false end
    if now - (I.writtenAt[uid] or -math.huge) < I.writeMs then return false end
    local record = registry.read and registry.read(uid)
    if record == nil or record.lifecycle ~= "active" then return false end
    local value = intent and { kind = intent.kind, target = intent.target, why = intent.why, name = intent.name, h = J.worldHours() } or nil
    local ok = registry.updateTransient(uid, record.revision, function(r)
        r.memory = r.memory or {}
        r.memory.jimmyIntent = value
    end)
    if ok == nil then return false end
    I.written[uid], I.writtenAt[uid] = intent, now
    I.metrics.written = I.metrics.written + 1
    return true
end

function I.sync(now)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return end
    local live = {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = actors.read(uid)
        if record ~= nil then
            local intent = I.compute(uid, now)
            local old = I.current[uid]
            if not same(old, intent) then
                local shell = shellOf(uid)
                if shell ~= nil then pcall(I.speak, uid, record, shell, I.lineFor(old, intent, record, now), now) end
                I.current[uid] = intent
            end
            pcall(I.write, uid, intent, now)
        end
    end
    for uid in pairs(I.current) do if not live[uid] then I.current[uid], I.written[uid] = nil, nil end end
end

-- ---------------------------------------------------------------- the hover tag (any machine)
-- A-Life's activity "combat" can outlast the fight (only its own paths out of one change it): where the NPC's AI runs
-- here its decision state is what it's really doing, so a record saying a fight while that state is no fight is stale.
function I.foughtHere(uid)
    if uid == nil then return nil end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    if type(state) ~= "table" then return nil end
    for _, u in ipairs(J.aiUids()) do if u == uid then return state.kind == "combat" end end
    return nil
end

function I.tagLine(record, player)
    if not enabled() or J.opt("NpcTags_Intent", true) ~= true or type(record) ~= "table" then return nil end
    local memory = type(record.memory) == "table" and record.memory or {}
    local me = J.playerKey(player)
    local ours = field(memory, "jimmyIntent")
    if type(ours) == "table" and J.worldHours() - (tonumber(ours.h) or -math.huge) <= I.freshHours then
        if ours.kind == "keep_away" then
            return { text = J.t(ours.target ~= nil and ours.target == me and "IGUI_ALJ_Intent_KeepAwayYou" or "IGUI_ALJ_Intent_KeepAway"), color = I.colors.wary }
        elseif ours.kind == "holding" then
            return { text = J.t("IGUI_ALJ_Intent_Holding"), color = I.colors.wary }
        elseif ours.kind == "rallying" then
            return { text = J.t("IGUI_ALJ_Intent_Rallying"), color = I.colors.friend }
        elseif ours.kind == "defending" then
            if ours.target ~= nil and ours.target == me then return { text = J.t("IGUI_ALJ_Intent_ProtectingYou"), color = I.colors.friend } end
            if type(ours.name) == "string" then return { text = J.t("IGUI_ALJ_Intent_Protecting", ours.name), color = I.colors.friend } end
            return { text = J.t("IGUI_ALJ_Intent_Defending"), color = I.colors.friend }
        end
    end
    if record.activity == "combat" and I.foughtHere(record.uid) ~= false then
        local kind = field(memory, "combatTargetKind")
        if kind == "player" then
            local key = field(memory, "combatTargetPlayerKey")
            if key ~= nil and key == me then return { text = J.t("IGUI_ALJ_Intent_AttackingYou"), color = I.colors.danger } end
            return { text = J.t("IGUI_ALJ_Intent_AttackingSomeone"), color = I.colors.danger }
        end
        if kind == "zombie" then return { text = J.t("IGUI_ALJ_Intent_Zombies"), color = I.colors.busy } end
        return { text = J.t("IGUI_ALJ_Intent_Fighting"), color = I.colors.danger }
    end
    if type(field(memory, "jimmyResident")) == "table" then return nil end   -- residents: their task line says it
    local key = I.intentKeys[record.intent] or I.activityKeys[record.activity]
    if key == nil then return nil end
    return { text = J.t(key), color = I.colors.busy }
end
J.tagLines = J.tagLines or {}
table.insert(J.tagLines, I.tagLine)

J.feature{
    id = "npc_intent",
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { intent_written = delta("intent_written", I.metrics.written), intent_spoken = delta("intent_spoken", I.metrics.spoken) }
    end,
}

if Events ~= nil and Events.OnTick then
    local nextMs = 0
    Events.OnTick.Add(function()
        local now = J.nowMs()
        if now < nextMs or not enabled() then return end
        nextMs = now + 500
        local ok, err = pcall(I.sync, now)
        if not ok then J.log("intent sync failed: " .. tostring(err)) end
    end)
end

return I
