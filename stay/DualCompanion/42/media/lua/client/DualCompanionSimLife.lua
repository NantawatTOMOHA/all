-- Stay With Me - Dual Companion: Sim Life data/decision core (B42.23)
-- Persistent, actor-local life profiles. This module does not execute engine actions,
-- alter vanilla moodles/health, or replace Stay With Me activities.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local SL = D.SimLife or {}
D.SimLife = SL

SL.VERSION = 1
SL.MAX_ACTIVITY_RECEIPTS = 32
SL.MAX_MEMORIES = 48
SL.MAX_RECENT_ACTIVITIES = 8
SL.MAX_ACTIVITY_KEY = 48
SL.MAX_MEMORY_TEXT = 120
SL.DEFAULT_NEED = 70

local TRAITS = {
    "sociable", "introverted", "active", "relaxed", "organized",
    "curious", "creative", "caring", "independent", "competitive",
}
local MOODS = {
    happy=true, sad=true, stressed=true, bored=true, tired=true,
    angry=true, relaxed=true, excited=true, neutral=true,
}
local ACTIVITIES = {
    cooking=true, reading=true, gardening=true, exercise=true, crafting=true,
    music=true, watching_tv=true, collecting=true, fishing=true, animal_care=true,
    conversation=true, shared_meal=true, eating=true, resting=true, cleaning=true, brushing_teeth=true,
}
local HOBBY_LIST = {
    "cooking", "reading", "gardening", "exercise", "crafting",
    "music", "watching_tv", "collecting", "fishing", "animal_care",
}
local HOBBIES = {}
for _, hobby in ipairs(HOBBY_LIST) do HOBBIES[hobby] = true end
local ACTIVITY_MOOD = {
    cooking="happy", reading="relaxed", gardening="relaxed", exercise="excited",
    crafting="happy", music="happy", watching_tv="relaxed", collecting="curious",
    fishing="relaxed", animal_care="happy", conversation="happy",
    shared_meal="happy", eating="happy", resting="relaxed", cleaning="neutral", brushing_teeth="relaxed",
}
local ACTIVITY_NEEDS = {
    cooking={hunger=8, fun=2}, reading={fun=6, energy=-1},
    gardening={fun=4, stress=-3}, exercise={energy=-8, fun=5, stress=-2},
    crafting={fun=6, stress=-2}, music={fun=7, stress=-3},
    watching_tv={fun=5, energy=2}, collecting={fun=5},
    fishing={fun=5, stress=-3}, animal_care={social=4, fun=3},
    conversation={social=9, fun=2}, shared_meal={social=6, hunger=8},
    eating={hunger=12, fun=1},
    resting={energy=12, stress=-5}, cleaning={order=8, energy=-2}, brushing_teeth={hygiene=12},
}

-- Viewpoint's Routine layer divides the day into nine blocks and adjusts the
-- activity weights produced by Chill. This add-on maps that design onto its
-- own supported activity catalog; it never imports or calls Viewpoint runtime.
local ROUTINE_BLOCKS = {
    {from=0, to=6, weights={resting=22, reading=4, watching_tv=2, exercise=-16, gardening=-12}},
    {from=6, to=8, weights={cooking=8, cleaning=8, exercise=8, resting=-4}},
    {from=8, to=10, weights={cooking=20, shared_meal=12, cleaning=4}},
    {from=10, to=12, weights={cleaning=18, crafting=6, watching_tv=-8}},
    {from=12, to=14, weights={cooking=16, shared_meal=16, cleaning=2}},
    {from=14, to=17, weights={reading=8, gardening=8, exercise=8, crafting=8,
        music=8, collecting=8, fishing=8, animal_care=8, conversation=8}},
    {from=17, to=19, weights={cooking=20, shared_meal=12, cleaning=2}},
    {from=19, to=22, weights={watching_tv=18, music=10, conversation=8,
        resting=8, exercise=-8, gardening=-8}},
    {from=22, to=24, weights={resting=22, reading=6, watching_tv=4, exercise=-16, gardening=-16}},
}
local MOOD_ACTIVITY_BONUS = {
    happy={conversation=10, shared_meal=8, music=8, animal_care=6},
    sad={conversation=14, shared_meal=8, music=6, resting=8, animal_care=8},
    stressed={resting=12, music=10, fishing=8, reading=6, exercise=-6},
    bored={reading=10, music=10, collecting=10, crafting=10, watching_tv=8, fishing=6},
    angry={resting=12, music=8, fishing=6, exercise=-8},
    relaxed={gardening=8, fishing=8, reading=6},
    excited={exercise=10, conversation=8, music=8, collecting=6},
    tired={resting=16, reading=6, watching_tv=6, exercise=-16, gardening=-10},
    neutral={},
}

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function clamp(value, low, high)
    if not finite(value) then return low end
    if value < low then return low end
    if value > high then return high end
    return math.floor(value + 0.5)
end

local function cleanId(value)
    local kind = type(value)
    if kind ~= "string" and kind ~= "number" then return nil end
    if kind == "number" and not finite(value) then return nil end
    local text = tostring(value)
    if text == "" or #text > 128 then return nil end
    return text
end

local function nowMs()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        if ok and finite(value) and value >= 0 then return value end
    end
    local bridge = rawget(_G, "Bridge")
    local tick = type(bridge) == "table" and tonumber(bridge.tick) or nil
    if finite(tick) and tick >= 0 then return tick * 16 end
    return 0
end

local NEED_DRIFT_KEYS = {"energy", "hunger", "social", "fun", "hygiene"}
local NEED_DRIFT_MAX_HOURS = 24
local NEED_DRIFT_RATES = {
    awake={energy=-0.8, hunger=-1.0, social=-0.35, fun=-0.5, hygiene=-0.25},
    resting={energy=0.5, hunger=-1.0, social=-0.35, fun=-0.5, hygiene=-0.25},
}

local function hash(text)
    local value = 5381
    for i = 1, #text do
        value = (value * 33 + string.byte(text, i)) % 2147483647
    end
    return value
end

local function copy(value, depth, seen)
    if type(value) ~= "table" then return value end
    depth = depth or 0
    seen = seen or {}
    if depth > 8 or seen[value] then return nil end
    seen[value] = true
    local out = {}
    for key, child in pairs(value) do
        local keyType = type(key)
        if keyType == "string" or (keyType == "number" and finite(key)) then
            out[key] = copy(child, depth + 1, seen)
        end
    end
    seen[value] = nil
    return out
end

local function storeRoot()
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or bridge.mp == true or type(bridge.store) ~= "table" then
        return nil, "Stay With Me single-player store unavailable"
    end
    local root = bridge.store.dualCompanionSimLife
    if root == nil then
        root = {version=SL.VERSION, profiles={}}
        bridge.store.dualCompanionSimLife = root
    elseif type(root) ~= "table" then
        if bridge.store.dualCompanionSimLifeCorruptBackup == nil then
            bridge.store.dualCompanionSimLifeCorruptBackup = root
        end
        root = {version=SL.VERSION, profiles={}}
        bridge.store.dualCompanionSimLife = root
    end
    local version = tonumber(root.version) or 0
    if version > SL.VERSION then return nil, "Sim Life save schema is newer than this addon" end
    if type(root.profiles) ~= "table" then
        if root.profiles ~= nil and root.profilesCorruptBackup == nil then
            root.profilesCorruptBackup = root.profiles
        end
        root.profiles = {}
    end
    root.version = SL.VERSION
    return root
end

local function actorId(slot)
    if slot ~= 1 and slot ~= 2 then return nil end
    local bridge = rawget(_G, "Bridge")
    local saved = type(bridge) == "table" and type(bridge.store) == "table" and bridge.store or nil
    if saved == nil then return nil end
    local id
    if slot == 1 then
        id = saved.bodyId
    else
        id = saved.dualCompanionBodyId
    end
    return cleanId(id)
end

local function newProfile(id)
    local personality = {}
    for index, trait in ipairs(TRAITS) do
        personality[trait] = 20 + (hash(id .. ":" .. trait .. ":" .. tostring(index)) % 61)
    end
    local hobby, best = HOBBY_LIST[1], -1
    local scores = {
        cooking=20 + personality.organized*.22 + personality.caring*.16 + personality.creative*.08,
        reading=20 + personality.curious*.24 + personality.introverted*.18,
        gardening=20 + personality.organized*.16 + personality.caring*.18 + personality.relaxed*.10,
        exercise=20 + personality.active*.32 + personality.competitive*.14,
        crafting=20 + personality.creative*.34 + personality.organized*.10,
        music=20 + personality.creative*.24 + personality.sociable*.14,
        watching_tv=20 + personality.relaxed*.24 + personality.introverted*.10,
        collecting=20 + personality.curious*.22 + personality.organized*.10,
        fishing=20 + personality.relaxed*.20 + personality.curious*.18,
        animal_care=20 + personality.caring*.32 + personality.sociable*.10,
    }
    for _, candidate in ipairs(HOBBY_LIST) do
        local score = scores[candidate] + (hash(id .. ":hobby:" .. candidate) % 100) / 100
        if score > best then hobby, best = candidate, score end
    end
    return {
        schema=SL.VERSION, actorId=id, personality=personality,
        mood={current="neutral", intensity=0, changedAt=nowMs(), untilAt=0},
        needs={energy=SL.DEFAULT_NEED, social=SL.DEFAULT_NEED, fun=SL.DEFAULT_NEED,
            hunger=SL.DEFAULT_NEED, hygiene=SL.DEFAULT_NEED, stress=20, order=50},
        needsDrift={energy=0, hunger=0, social=0, fun=0, hygiene=0},
        hobbies={primary=hobby, likes={[hobby]=true}, dislikes={}, affinity={[hobby]=10}},
        habits={}, activityCounts={}, recentActivities={}, memories={}, activityReceipts={},
        totalActivities=0, autonomyEnabled=false, lastRestNight=nil, createdAt=nowMs(), updatedAt=nowMs(),
    }
end

local function orderedValues(source)
    local indexed = {}
    if type(source) ~= "table" then return indexed end
    for key, value in pairs(source) do
        if type(key) == "number" and finite(key) and key >= 1 and key == math.floor(key) then
            indexed[#indexed + 1] = {index=key, value=value}
        end
    end
    table.sort(indexed, function(a, b) return a.index < b.index end)
    local values = {}
    for _, entry in ipairs(indexed) do values[#values + 1] = entry.value end
    return values
end

local function normalizeProfile(profile, id)
    if type(profile) ~= "table" then return newProfile(id) end
    if cleanId(profile.actorId) ~= id then return newProfile(id) end
    local defaults = newProfile(id)
    if type(profile.personality) ~= "table" then profile.personality = {} end
    for _, trait in ipairs(TRAITS) do
        if profile.personality[trait] == nil then
            profile.personality[trait] = defaults.personality[trait]
        else
            profile.personality[trait] = clamp(profile.personality[trait], 0, 100)
        end
    end
    if type(profile.mood) ~= "table" then profile.mood = {} end
    if not MOODS[profile.mood.current] then profile.mood.current = "neutral" end
    profile.mood.intensity = clamp(profile.mood.intensity, 0, 100)
    profile.mood.changedAt = finite(profile.mood.changedAt) and profile.mood.changedAt or nowMs()
    profile.mood.untilAt = finite(profile.mood.untilAt) and profile.mood.untilAt or 0
    if profile.mood.untilAt > 0 and nowMs() >= profile.mood.untilAt then
        profile.mood.current, profile.mood.intensity = "neutral", 0
        profile.mood.changedAt, profile.mood.untilAt = nowMs(), 0
    end
    if type(profile.needs) ~= "table" then profile.needs = {} end
    for _, need in ipairs({"energy","social","fun","hunger","hygiene","stress","order"}) do
        if profile.needs[need] == nil then profile.needs[need] = defaults.needs[need]
        else profile.needs[need] = clamp(profile.needs[need], 0, 100) end
    end
    local cleanNeedsDrift = {}
    if type(profile.needsDrift) == "table" then
        for _, need in ipairs(NEED_DRIFT_KEYS) do
            local remainder = profile.needsDrift[need]
            cleanNeedsDrift[need] = finite(remainder)
                and math.max(-0.999999, math.min(0.999999, remainder)) or 0
        end
    else
        for _, need in ipairs(NEED_DRIFT_KEYS) do cleanNeedsDrift[need] = 0 end
    end
    profile.needsDrift = cleanNeedsDrift
    if not finite(profile.needsUpdatedAtWorldHours) or profile.needsUpdatedAtWorldHours < 0 then
        profile.needsUpdatedAtWorldHours = nil
    end
    if type(profile.hobbies) ~= "table" then profile.hobbies = {} end
    if not HOBBIES[profile.hobbies.primary] then profile.hobbies.primary = defaults.hobbies.primary end
    if type(profile.hobbies.likes) ~= "table" then profile.hobbies.likes = {} end
    if type(profile.hobbies.dislikes) ~= "table" then profile.hobbies.dislikes = {} end
    if type(profile.hobbies.affinity) ~= "table" then profile.hobbies.affinity = {} end
    for key, value in pairs(profile.hobbies.affinity) do
        if type(key) ~= "string" or not ACTIVITIES[key] or not finite(value) then
            profile.hobbies.affinity[key] = nil
        else
            profile.hobbies.affinity[key] = clamp(value, 0, 100)
        end
    end
    for key, value in pairs(profile.hobbies.likes) do
        if type(key) ~= "string" or value ~= true or not ACTIVITIES[key] then profile.hobbies.likes[key] = nil end
    end
    for key, value in pairs(profile.hobbies.dislikes) do
        if type(key) ~= "string" or value ~= true or not ACTIVITIES[key] then profile.hobbies.dislikes[key] = nil end
    end
        -- A damaged/merged save can contain the same activity in both maps.
    -- Resolve the conflict conservatively: an explicit dislike wins, rather
    -- than allowing the positive and negative score modifiers to cancel out.
    for activity in pairs(profile.hobbies.dislikes) do
        profile.hobbies.likes[activity] = nil
    end
-- Rebuild bounded collections from the known activity catalog. Save files can
    -- be edited, partially written, or carry obsolete keys; never let arbitrary
    -- keys/sparse arrays grow persistent profile state without a hard bound.
    local cleanHabits = {}
    if type(profile.habits) == "table" then
        for activity, habit in pairs(profile.habits) do
            if type(activity) == "string" and ACTIVITIES[activity] and type(habit) == "table" then
                cleanHabits[activity] = {
                    count=clamp(habit.count, 0, 2147483647),
                    strength=clamp(habit.strength, 0, 100),
                    lastAt=finite(habit.lastAt) and math.max(0, habit.lastAt) or 0,
                }
            end
        end
    end
    profile.habits = cleanHabits

    local cleanCounts = {}
    if type(profile.activityCounts) == "table" then
        for activity, count in pairs(profile.activityCounts) do
            if type(activity) == "string" and ACTIVITIES[activity] then
                cleanCounts[activity] = clamp(count, 0, 2147483647)
            end
        end
    end
    profile.activityCounts = cleanCounts

    local cleanRecent = {}
    if type(profile.recentActivities) == "table" then
        for _, activity in ipairs(orderedValues(profile.recentActivities)) do
            if type(activity) == "string" and ACTIVITIES[activity] then
                cleanRecent[#cleanRecent + 1] = activity
            end
        end
    end
    while #cleanRecent > SL.MAX_RECENT_ACTIVITIES do table.remove(cleanRecent, 1) end
    profile.recentActivities = cleanRecent

    local cleanMemories = {}
    if type(profile.memories) == "table" then
        for _, memory in ipairs(orderedValues(profile.memories)) do
            if type(memory) == "table" then
                if memory.kind == "activity" and ACTIVITIES[memory.activity]
                        and (memory.outcome == "completed" or memory.outcome == "interrupted"
                            or memory.outcome == "failed" or memory.outcome == "declined") then
                    cleanMemories[#cleanMemories + 1] = {
                        at=finite(memory.at) and math.max(0, memory.at) or 0,
                        kind="activity", activity=memory.activity, outcome=memory.outcome,
                        note=type(memory.note) == "string" and memory.note:sub(1, SL.MAX_MEMORY_TEXT) or nil,
                        mood=MOODS[memory.mood] and memory.mood or "neutral",
                    }
                elseif memory.kind == "mood" and MOODS[memory.mood] then
                    cleanMemories[#cleanMemories + 1] = {
                        at=finite(memory.at) and math.max(0, memory.at) or 0,
                        kind="mood", mood=memory.mood,
                        intensity=clamp(memory.intensity, 0, 100),
                        reason=type(memory.reason) == "string" and memory.reason:sub(1, SL.MAX_MEMORY_TEXT) or "mood_changed",
                    }
                end
            end
        end
    end
    while #cleanMemories > SL.MAX_MEMORIES do table.remove(cleanMemories, 1) end
    profile.memories = cleanMemories
    local cleanCooldowns = {}
    if type(profile.cooldowns) == "table" then
        local count = 0
        for key, untilHours in pairs(profile.cooldowns) do
            if type(key) == "string" and #key > 0 and #key <= 48
                    and key:match("^[%w_%-]+$") ~= nil
                    and finite(untilHours) and untilHours >= 0 then
                count = count + 1
                if count <= 16 then cleanCooldowns[key] = untilHours end
            end
        end
    end
    profile.cooldowns = cleanCooldowns
    local receiptEntries = {}
    if type(profile.activityReceipts) == "table" then
        for operationId, recordedAt in pairs(profile.activityReceipts) do
            if type(operationId) == "string" and #operationId > 0 and #operationId <= 128
                    and operationId:match("^[%w_:%-%.]+$") ~= nil
                    and finite(recordedAt) and recordedAt >= 0 then
                receiptEntries[#receiptEntries + 1] = {id=operationId, at=recordedAt}
            end
        end
    end
    table.sort(receiptEntries, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.id < b.id
    end)
    local cleanReceipts = {}
    for index = 1, math.min(SL.MAX_ACTIVITY_RECEIPTS, #receiptEntries) do
        local entry = receiptEntries[index]
        cleanReceipts[entry.id] = entry.at
    end
    profile.activityReceipts = cleanReceipts
    profile.totalActivities = clamp(profile.totalActivities, 0, 2147483647)
    profile.autonomyEnabled = profile.autonomyEnabled == true
    if type(profile.lastRestNight) ~= "string" or #profile.lastRestNight > 32 then
        profile.lastRestNight = nil
    end
    profile.createdAt = finite(profile.createdAt) and profile.createdAt or nowMs()
    profile.updatedAt = finite(profile.updatedAt) and profile.updatedAt or nowMs()
    profile.schema = SL.VERSION
    return profile
end

local function ensureProfile(slot)
    local id = actorId(slot)
    if id == nil then return nil, "companion persistent identity unavailable" end
    local root, err = storeRoot()
    if root == nil then return nil, err end
    local profile = root.profiles[id]
    if profile == nil then
        profile = newProfile(id)
        root.profiles[id] = profile
    else
        if type(profile) == "table" and finite(tonumber(profile.schema))
                and tonumber(profile.schema) > SL.VERSION then
            return nil, "companion profile schema is newer than this addon"
        elseif type(profile) == "table" and cleanId(profile.actorId) ~= id then
            local backupKey = id .. ":corrupt-profile"
            if root.profiles[backupKey] == nil then root.profiles[backupKey] = copy(profile) end
            profile = newProfile(id)
        else
            profile = normalizeProfile(profile, id)
        end
        root.profiles[id] = profile
    end
    return profile, nil, id
end

function SL.ensure(slot)
    local profile, err, id = ensureProfile(slot)
    if profile == nil then return false, err end
    return true, {slot=slot, actorId=id, schema=profile.schema, hobby=profile.hobbies.primary}
end

function SL.markRestNight(slot, nightKey)
    if slot ~= 2 then return false, "only Companion 2 may persist an autonomous rest night" end
    if type(nightKey) ~= "string" or nightKey == "" or #nightKey > 32 then
        return false, "invalid in-game night identity"
    end
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    profile.lastRestNight = nightKey
    profile.updatedAt = nowMs()
    return true
end

function SL.isAutonomyEnabled(slot)
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    return profile.autonomyEnabled == true
end

-- Passive needs are profile-only simulation: they never alter vanilla moodles,
-- health, inventory, or movement. Only Companion 2 may advance this autonomous
-- profile, and only from the caller-supplied GameTime world-age clock.
function SL.advanceNeeds(slot, worldAgeHours, resting)
    if slot ~= 2 then return false, "passive needs are restricted to Companion 2" end
    if not finite(worldAgeHours) or worldAgeHours < 0 then
        return false, "world age must be a finite non-negative number"
    end
    if type(resting) ~= "boolean" then return false, "resting flag must be boolean" end
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    local previous = profile.needsUpdatedAtWorldHours
    if not finite(previous) or previous < 0 then
        profile.needsUpdatedAtWorldHours = worldAgeHours
        profile.updatedAt = nowMs()
        return true, {initialized=true, elapsedHours=0, appliedHours=0}
    end
    if worldAgeHours < previous then
        -- World rollback/load migration: reset the baseline and fractional
        -- accumulators instead of applying negative or duplicate need changes.
        profile.needsUpdatedAtWorldHours = worldAgeHours
        for _, need in ipairs(NEED_DRIFT_KEYS) do profile.needsDrift[need] = 0 end
        profile.updatedAt = nowMs()
        return true, {clockReset=true, elapsedHours=0, appliedHours=0}
    end
    local elapsed = worldAgeHours - previous
    profile.needsUpdatedAtWorldHours = worldAgeHours
    if elapsed <= 0 then
        return true, {elapsedHours=0, appliedHours=0}
    end
    -- Bound a corrupt or unexpectedly large world-age jump. The baseline is
    -- still moved forward, so a bad timestamp cannot repeatedly drain needs.
    local applied = math.min(elapsed, NEED_DRIFT_MAX_HOURS)
    local rates = resting and NEED_DRIFT_RATES.resting or NEED_DRIFT_RATES.awake
    for _, need in ipairs(NEED_DRIFT_KEYS) do
        local accumulated = profile.needsDrift[need] + applied * rates[need]
        local whole = accumulated >= 0
            and math.floor(accumulated + 0.000000001)
            or math.ceil(accumulated - 0.000000001)
        local nextValue = whole ~= 0
            and clamp(profile.needs[need] + whole, 0, 100) or profile.needs[need]
        profile.needs[need] = nextValue
        if (nextValue == 0 and accumulated < 0) or (nextValue == 100 and accumulated > 0) then
            -- Do not bank overflow while a need is already at its hard bound.
            profile.needsDrift[need] = 0
        else
            profile.needsDrift[need] = accumulated - whole
        end
    end
    profile.updatedAt = nowMs()
    return true, {elapsedHours=elapsed, appliedHours=applied, capped=elapsed > NEED_DRIFT_MAX_HOURS}
end

function SL.getProfile(slot)
    local profile, err = ensureProfile(slot)
    if profile == nil then return nil, err end
    return copy(profile)
end

-- Actor-local, save-persistent cooldowns use GameTime world-age hours.
-- They are profile data, not Bridge.store singleton task fields.
function SL.cooldownLeft(slot, key, worldAgeHours)
    if slot ~= 2 then return nil, "only Companion 2 may read autonomous cooldowns" end
    if type(key) ~= "string" or #key == 0 or #key > 48 or key:match("^[%w_%-]+$") == nil
            or not finite(worldAgeHours) or worldAgeHours < 0 then
        return nil, "invalid cooldown identity or world-age clock"
    end
    local profile, err = ensureProfile(slot)
    if profile == nil then return nil, err end
    local untilHours = profile.cooldowns[key]
    if not finite(untilHours) or untilHours < 0 then return 0 end
    local remaining = untilHours - worldAgeHours
    if remaining <= 0 then
        profile.cooldowns[key] = nil
        profile.updatedAt = nowMs()
        return 0
    end
    return remaining
end

function SL.setCooldown(slot, key, untilWorldAgeHours)
    if slot ~= 2 then return false, "only Companion 2 may set autonomous cooldowns" end
    if type(key) ~= "string" or #key == 0 or #key > 48 or key:match("^[%w_%-]+$") == nil
            or not finite(untilWorldAgeHours) or untilWorldAgeHours < 0 then
        return false, "invalid cooldown identity or expiry"
    end
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    local exists = profile.cooldowns[key] ~= nil
    local count = 0
    for _ in pairs(profile.cooldowns) do count = count + 1 end
    if not exists and count >= 16 then return false, "profile cooldown capacity reached" end
    profile.cooldowns[key] = untilWorldAgeHours
    profile.updatedAt = nowMs()
    return true
end

function SL.setMood(slot, mood, intensity, durationMs, reason)
    if not MOODS[mood] then return false, "unknown mood" end
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    local duration = durationMs == nil and 0 or durationMs
    if not finite(duration) or duration < 0 or duration > 86400000 then
        return false, "invalid mood duration"
    end
    profile.mood.current = mood
    profile.mood.intensity = clamp(intensity or 50, 0, 100)
    profile.mood.changedAt = nowMs()
    profile.mood.untilAt = duration > 0 and (profile.mood.changedAt + duration) or 0
    profile.updatedAt = nowMs()
    local text = type(reason) == "string" and reason:sub(1, SL.MAX_MEMORY_TEXT) or "mood_changed"
    profile.memories[#profile.memories + 1] = {
        at=profile.updatedAt, kind="mood", mood=mood, intensity=profile.mood.intensity, reason=text,
    }
    while #profile.memories > SL.MAX_MEMORIES do table.remove(profile.memories, 1) end
    return true
end

function SL.setPreference(slot, activity, preference)
    if not ACTIVITIES[activity] then return false, "unknown activity" end
    if preference ~= "like" and preference ~= "dislike" and preference ~= "neutral" then
        return false, "preference must be like, dislike, or neutral"
    end
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    profile.hobbies.likes[activity] = preference == "like" and true or nil
    profile.hobbies.dislikes[activity] = preference == "dislike" and true or nil
    -- Explicit preference is a separate signal from learned experience.
    -- Do not manufacture a zero-affinity entry for an activity the actor has
    -- never tried: missing affinity is interpreted as the neutral baseline (50).
    local affinity = profile.hobbies.affinity[activity]
    if affinity ~= nil then
        profile.hobbies.affinity[activity] = clamp(affinity, 0, 100)
    end
    profile.updatedAt = nowMs()
    return true
end

function SL.recordActivity(slot, activity, outcome, note, operationId)
    if not ACTIVITIES[activity] then return false, "unknown activity" end
    if outcome ~= "completed" and outcome ~= "interrupted" and outcome ~= "failed" and outcome ~= "declined" then
        return false, "invalid activity outcome"
    end
    if operationId ~= nil and (type(operationId) ~= "string" or #operationId == 0
            or #operationId > 128 or operationId:match("^[%w_:%-%.]+$") == nil) then
        return false, "invalid activity idempotency key"
    end
    local profile, err = ensureProfile(slot)
    if profile == nil then return false, err end
    if operationId ~= nil and profile.activityReceipts[operationId] ~= nil then
        return true, "already-recorded"
    end
    local at = nowMs()
    if not finite(at) or at < 0 then return false, "activity clock unavailable" end
    local count = clamp(profile.activityCounts[activity], 0, 2147483647)
    profile.activityCounts[activity] = count + 1
    profile.totalActivities = clamp(profile.totalActivities + 1, 0, 2147483647)
    if outcome == "completed" then
        local habit = profile.habits[activity]
        if type(habit) ~= "table" then habit = {count=0, strength=0, lastAt=0} end
        habit.count = clamp(habit.count, 0, 2147483647) + 1
        habit.strength = clamp(habit.strength + 2, 0, 100)
        habit.lastAt = at
        profile.habits[activity] = habit
        -- First successful experience starts at neutral (50), not zero.
        -- Otherwise a new activity would be penalized despite just being completed.
        local previousAffinity = profile.hobbies.affinity[activity]
        if not finite(previousAffinity) then previousAffinity = 50 end
        profile.hobbies.affinity[activity] = clamp(previousAffinity + 2, 0, 100)
        if activity == profile.hobbies.primary then
            profile.needs.fun = clamp(profile.needs.fun + 5, 0, 100)
        end
        local deltas = ACTIVITY_NEEDS[activity] or {}
        for need, delta in pairs(deltas) do
            if profile.needs[need] ~= nil then profile.needs[need] = clamp(profile.needs[need] + delta, 0, 100) end
        end
        if ACTIVITY_MOOD[activity] ~= nil then
            profile.mood.current = ACTIVITY_MOOD[activity]
            profile.mood.intensity = clamp(profile.mood.intensity + 5, 0, 100)
            profile.mood.changedAt = at
            profile.mood.untilAt = at + 180000
        end
    elseif outcome == "failed" then
        profile.needs.stress = clamp(profile.needs.stress + 4, 0, 100)
    end
    profile.recentActivities[#profile.recentActivities + 1] = activity
    while #profile.recentActivities > SL.MAX_RECENT_ACTIVITIES do table.remove(profile.recentActivities, 1) end
    profile.memories[#profile.memories + 1] = {
        at=at, kind="activity", activity=activity, outcome=outcome,
        note=type(note) == "string" and note:sub(1, SL.MAX_MEMORY_TEXT) or nil,
        mood=profile.mood.current,
    }
    while #profile.memories > SL.MAX_MEMORIES do table.remove(profile.memories, 1) end
    if operationId ~= nil then
        local count, oldestId, oldestAt = 0, nil, math.huge
        for existingId, recordedAt in pairs(profile.activityReceipts) do
            count = count + 1
            if recordedAt < oldestAt or (recordedAt == oldestAt
                    and (oldestId == nil or existingId < oldestId)) then
                oldestId, oldestAt = existingId, recordedAt
            end
        end
        if count >= SL.MAX_ACTIVITY_RECEIPTS and oldestId ~= nil then
            profile.activityReceipts[oldestId] = nil
        end
        profile.activityReceipts[operationId] = at
    end
    profile.updatedAt = at
    return true
end

local function isAvailable(available, activity)
    if type(available) ~= "table" then return true end
    if available[activity] == true then return true end
    -- Do not use ipairs here: availability can be assembled from optional
    -- activity providers and may contain holes. ipairs stops at the first nil,
    -- silently hiding every later valid activity from the planner.
    for key, value in pairs(available) do
        if type(key) == "number" and finite(key) and key >= 1
                and key == math.floor(key) and value == activity then
            return true
        end
    end
    return false
end

function SL.chooseActivity(slot, context)
    if context ~= nil and type(context) ~= "table" then return nil, "context must be a table" end
    context = context or {}
    if context.safe ~= nil and type(context.safe) ~= "boolean" then
        return nil, "safe context flag must be boolean"
    end
    if context.safe == false then return {activity="seek_safety", score=1000, reason="unsafe_location"} end
    if context.hour ~= nil and (not finite(context.hour) or context.hour < 0 or context.hour >= 24) then
        return nil, "hour context must be a finite number from 0 to 23"
    end
    if context.indoor ~= nil and type(context.indoor) ~= "boolean" then
        return nil, "indoor context flag must be boolean"
    end
    if context.weather ~= nil and (type(context.weather) ~= "string" or #context.weather > 32) then
        return nil, "weather context must be a short string"
    end
    if context.available ~= nil and type(context.available) ~= "table" then
        return nil, "available activities context must be a table"
    end
    local profile, err = ensureProfile(slot)
    if profile == nil then return nil, err end
    local p, n = profile.personality, profile.needs
    local hour = context.hour == nil and 12 or math.floor(context.hour)
    local indoor = context.indoor == true
    local weather = type(context.weather) == "string" and string.lower(context.weather) or "clear"
    local rain = weather == "rain" or weather == "storm"
    local candidates = {}
    for activity in pairs(ACTIVITIES) do
        if isAvailable(context.available, activity) then
            local score, reasons = 20, {}
            local function add(amount, reason)
                score = score + amount
                if math.abs(amount) >= 5 then reasons[#reasons + 1] = reason end
            end
            if activity == "conversation" or activity == "shared_meal" then add((p.sociable - 50) * .22, "sociable") end
            if activity == "reading" or activity == "watching_tv" then add((p.introverted - 50) * .16, "introverted") end
            if activity == "exercise" then add((p.active - 50) * .30, "active") end
            if activity == "resting" or activity == "fishing" then add((p.relaxed - 50) * .18, "relaxed") end
            if activity == "cleaning" or activity == "cooking" then add((p.organized - 50) * .18, "organized") end
            if activity == "collecting" or activity == "reading" then add((p.curious - 50) * .18, "curious") end
            if activity == "crafting" or activity == "music" then add((p.creative - 50) * .18, "creative") end
            if activity == "animal_care" or activity == "cooking" then add((p.caring - 50) * .16, "caring") end
            if activity == "gardening" or activity == "collecting" then add((p.independent - 50) * .12, "independent") end
            if activity == "exercise" or activity == "collecting" then add((p.competitive - 50) * .12, "competitive") end
            if activity == profile.hobbies.primary then add(16, "personal_hobby") end
            if profile.hobbies.likes[activity] then add(24, "liked_activity") end
            if profile.hobbies.dislikes[activity] then add(-40, "disliked_activity") end
            -- Completed activities gradually build actor-local affinity. Use a
            -- neutral midpoint for older profiles without an explicit affinity
            -- entry, so migration does not penalize activities they have never
            -- tried. Explicit likes/dislikes remain stronger than learned affinity.
            local affinity = clamp(profile.hobbies.affinity[activity] or 50, 0, 100)
            add((affinity - 50) * 0.12, "learned_affinity")
            if n.energy < 30 then
                if activity == "resting" or activity == "watching_tv" or activity == "reading" then add(22, "low_energy") end
                if activity == "exercise" then add(-35, "low_energy") end
            end
            -- Need values are satisfaction scales (0 = unmet, 100 = satisfied).
            -- Hygiene is not inferred from generic cleaning. Only the actor-owned Brush Teeth task may improve it.
            if n.hygiene < 30 and activity == "brushing_teeth" then
                add(24, "hygiene_need")
            elseif n.hygiene < 50 and activity == "brushing_teeth" then
                add(12, "hygiene_need")
            end
            if n.hunger < 30 and (activity == "eating" or activity == "cooking" or activity == "shared_meal") then
                add(24, "hunger_need")
            elseif n.hunger < 50 and (activity == "eating" or activity == "cooking" or activity == "shared_meal") then
                add(12, "hunger_need")
            end
            if n.social < 30 and (activity == "conversation" or activity == "shared_meal" or activity == "animal_care") then add(20, "social_need") end
            if n.fun < 30 and activity ~= "cleaning" then add(14, "fun_need") end
            if n.order < 30 and activity == "cleaning" then
                add(18, "order_need")
            elseif n.order < 50 and activity == "cleaning" then
                add(9, "order_need")
            end
            if n.stress > 65 and (activity == "resting" or activity == "music" or activity == "fishing" or activity == "reading") then add(18, "stress_relief") end
            if indoor and (activity == "gardening" or activity == "fishing" or activity == "exercise") then add(-8, "indoors") end
            if rain and (activity == "gardening" or activity == "fishing") then add(-18, "weather") end
            local routine
            for _, block in ipairs(ROUTINE_BLOCKS) do
                if hour >= block.from and hour < block.to then routine = block; break end
            end
            if routine ~= nil then
                local routineBonus = routine.weights[activity]
                if routineBonus == nil and hour >= 14 and hour < 17 and HOBBIES[activity] then
                    routineBonus = 6
                end
                if routineBonus ~= nil then add(routineBonus, "daily_routine") end
            end
            local moodWeights = MOOD_ACTIVITY_BONUS[profile.mood.current] or MOOD_ACTIVITY_BONUS.neutral
            local moodBonus = moodWeights[activity]
            local moodIntensity = clamp(profile.mood.intensity, 0, 100) / 100
            if moodBonus ~= nil and moodIntensity > 0 then
                add(moodBonus * moodIntensity, "current_mood")
            end
            for index = math.max(1, #profile.recentActivities - 2), #profile.recentActivities do
                if profile.recentActivities[index] == activity then add(-8, "recently_repeated") end
            end
            local habit = profile.habits[activity]
            if type(habit) == "table" then add(math.min(10, clamp(habit.strength, 0, 100) * .10), "habit") end
            score = math.max(0, score)
            candidates[#candidates + 1] = {
                activity=activity, score=score, reasons=reasons,
                tie=(hash(tostring(profile.actorId) .. ":" .. activity .. ":" .. tostring(math.floor(nowMs()/60000))) % 1000),
            }
        end
    end
    table.sort(candidates, function(a,b)
        if a.score ~= b.score then return a.score > b.score end
        if a.tie ~= b.tie then return a.tie < b.tie end
        return a.activity < b.activity
    end)
    local chosen = candidates[1]
    if chosen == nil then return nil, "no available activity" end
    local reason = #chosen.reasons > 0 and table.concat(chosen.reasons, ",") or "personality_and_context"
    return {activity=chosen.activity, score=chosen.score, reason=reason, actorId=profile.actorId}
end

function SL.getStatus(slot)
    local profile, err, id = ensureProfile(slot)
    if profile == nil then return nil, err end
    return {
        slot=slot, actorId=id, schema=profile.schema, hobby=profile.hobbies.primary,
        mood=profile.mood.current, intensity=profile.mood.intensity,
        totalActivities=profile.totalActivities, memories=#profile.memories,
    }
end

-- Initialize only profiles whose exact identities are already saved. The
-- secondary is also lazily initialized by its own actor update after spawn/rebind.
function SL.initializeSavedProfiles()
    local bridge = rawget(_G, "Bridge")
    local saved = type(bridge) == "table" and type(bridge.store) == "table" and bridge.store or nil
    if saved == nil or bridge.mp == true then return false, "Stay With Me store unavailable" end
    local initialized = 0
    if cleanId(saved.bodyId) ~= nil then
        local ok = SL.ensure(1)
        if ok then initialized = initialized + 1 end
    end
    if cleanId(saved.dualCompanionBodyId) ~= nil then
        local ok = SL.ensure(2)
        if ok then initialized = initialized + 1 end
    end
    return true, initialized
end

print("[DualCompanion] Sim Life core loaded (v" .. tostring(SL.VERSION) .. ")")
