-- Till Death Do Us Part / WolfBond B42.21 v1.1.37
-- Car Song Duets + confirmed crash / conservative impact chatter.
-- Content/presentation-only client module; no movement, combat, or scoring writes.
-- No OnTick/OnPlayerUpdate hooks or polling. Existing EveryTenMinutes cadence
-- and vanilla event callbacks; Vehicle Events API is OPTIONAL.
-- Pre-1931 public-domain/traditional songs and ORIGINAL verses only.
WolfBond = WolfBond or {}
WolfBond.CarChatter = WolfBond.CarChatter or {}
local CC = WolfBond.CarChatter
if CC._registered == true then return end

CC.version = "v1.1.37-driving-duets-and-generic-impact-dialogue"
CC.enabled = CC.enabled ~= false
CC.debug = CC.debug == true
CC.state = CC.state or {}
local S = CC.state
local MEMORY_KEY = "WolfBond_CarChatterMemory_v1"
local SONG_COOLDOWN_HOURS = 1.5
local IMPACT_COOLDOWN_HOURS = 0.045 -- 2.7 in-game minutes
local GENERIC_IMPACT_MIN_LOSS = 3
local MIN_SING_SPEED_KMH = 9

-- Three categories: public-domain songs, brand-new original songs, and
-- 1993-or-earlier song-name memories (NO non-public-domain lyrics).
-- A duet is four short lines, alternating between the two bonded spouses.
local DUETS = {
    {key="daisy", sung=true, title="Daisy Bell (1892, public domain)",
     lines={"Daisy, Daisy, give me your answer, do.",
            "I'm half crazy, all for the love of you.",
            "It won't be a stylish marriage.",
            "I can't afford a carriage."}},
    {key="bonnie", sung=true, title="My Bonnie Lies over the Ocean (traditional)",
     lines={"My Bonnie lies over the ocean.",
            "My Bonnie lies over the sea.",
            "My Bonnie lies over the ocean.",
            "Oh, bring back my Bonnie to me."}},
    {key="rowboat", sung=true, title="Row, Row, Row Your Boat (traditional)",
     lines={"Row, row, row your boat.",
            "Gently down the stream.",
            "Merrily, merrily, merrily, merrily.",
            "Life is but a dream."}},
    {key="auld_lang", sung=true, title="Auld Lang Syne (traditional)",
     lines={"Should old acquaintance be forgot,",
            "And never brought to mind?",
            "Should old acquaintance be forgot,",
            "And days of auld lang syne?"}},
    {key="map_waltz", sung=true, title="Road Map Waltz (original)",
     lines={"Left at the oak and right at the sign,",
            "Tell me the exit and I'll keep the time.",
            "Miles in the mirror and miles still to go,",
            "As long as we're together, take the road slow."}},
    {key="coffee_dawn", sung=true, title="Coffee at Dawn (original)",
     lines={"Coffee at sunrise, the windows all fogged,",
            "I'd take a cup if the kettle weren't lost.",
            "We have a thermos and half of a plan,",
            "Then pass me the thermos, my favorite man."}},
    {key="seatbelt", sung=true, title="Two Seats, One Road (original)",
     lines={"Two seats, one road, and a map with a tear,",
            "I've got the wheel, so you watch over here.",
            "You watch the corners, I'll watch the sky,",
            "And we'll get back home by and by."}},
    {key="gas_gauge", sung=true, title="Gas Gauge Blues (original)",
     lines={"The fuel gauge's low and the road looks long,",
            "Then sing a little louder; that's a terrible song.",
            "A bad little song beats a silent drive,",
            "If we find a gas station, we'll both survive."}},
    {key="rainy_road", sung=true, title="Rainy Road Chorus (original)",
     lines={"Rain on the windshield, the wipers keep time,",
            "Your singing is crooked, but so is my rhyme.",
            "We'll keep our headlights where the road bends away,",
            "And finish this chorus on a brighter day."}},
    {key="old_highway", sung=true, title="Old Highway Harmony (original)",
     lines={"One mile, two miles, nobody in sight,",
            "You sing the chorus and I'll steer us right.",
            "A road isn't lonely when I've got your voice,",
            "Good. Then your next verse is entirely your choice."}},
    -- Titles and reminiscences, not protected lyrics.
    {key="take_on_me", title="Take On Me (1985, title reference only)",
     lines={"Remember 'Take On Me' on the radio?",
            "I remember you attempting that high note.",
            "Attempting? I was magnificent.",
            "You were loud. I'll give you magnificent enthusiasm."}},
    {key="time_after_time", title="Time After Time (1983, title reference only)",
     lines={"That old 'Time After Time' tune is stuck in my head.",
            "The one we'd hum on long drives?",
            "Yeah. I miss those rides, not the traffic.",
            "Well, we've got the road and each other."}},
    {key="stand_by_me", title="Stand by Me (1961, title reference only)",
     lines={"You remember 'Stand by Me'?",
            "I remember how you insisted on singing along.",
            "I had excellent taste in passenger entertainment.",
            "Still do. Keep your eyes on the road, though."}},
    {key="fast_car", title="Fast Car (1988, title reference only)",
     lines={"A song called 'Fast Car' feels a little too accurate today.",
            "Not with this engine. We're barely a slow car.",
            "You're ruining the dramatic part.",
            "Somebody has to keep the car running through it."}},
}

local IMPACT_LINES = {
    crash = {
        {"Hey! Are you hurt?", "I'm here. Slow us down and find a safe spot."},
        {"That was hard. Talk to me.", "I'm all right enough to answer. Check yourself too."},
        {"Easy, easy! Pull over when you can.", "I will. Just keep your seat belt on."},
        {"That hit knocked the breath out of me.", "Then we stop and check both of us."},
        {"Don't try to drive through the pain.", "I won't. We need to know what's damaged."},
        {"Look at me a second. You okay?", "Still with you. Let's get clear and check the car."},
    },
    impact = {
        {"Oof. That one sounded rough.", "Yeah. Let's check the panels when we can stop."},
        {"Hope that's only a scratch.", "We'll know when we get somewhere safe."},
        {"That may have left a dent.", "Better the car than either of us."},
        {"Well, the paint probably won't thank us.", "The paint can complain after we park."},
        {"Did you feel that bump?", "I did. I'm keeping my eyes on the road."},
        {"That sounded like a body panel rattling.", "We'll inspect it before the next trip."},
        {"Please tell me the wheels are still straight.", "They feel okay. I'll take it easy."},
        {"I heard a scrape along the side.", "Same. Let's check for damage at a safe stop."},
        {"The car just made a very expensive noise.", "Maybe. Let's not guess until we look."},
        {"That was an unpleasant little jolt.", "Agreed. I'd prefer no encore."},
        {"I hope that didn't damage the suspension.", "I'll listen for anything different."},
        {"Our car is collecting battle scars.", "As long as we don't collect injuries."},
    },
    zombie = {
        {"That was one of them!", "I saw it. Eyes forward; we're not stopping here."},
        {"That impact was a zombie, wasn't it?", "Yeah. Stay buckled and watch the road."},
        {"I hate that sound.", "Me too. We'll check the car when it's safe."},
        {"Another one under the wheels.", "I know. Keep an eye out for the next."},
        {"Are you okay after that?", "I'm okay. The car might need a look."},
        {"Don't look back. Watch the next turn.", "Already watching. Stay with me."},
    },
}

local function safe(fn, fallback)
    local ok, val = pcall(fn)
    if ok then return val end
    if CC.debug then print("[TDDUP CarChatter] safe error=" .. tostring(val)) end
    return fallback
end

local function log(line)
    if CC.debug then
        local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
        original("[TDDUP CarChatter v1.1.37] " .. tostring(line))
    end
end

local function nowHours()
    if type(getGameTime) == "function" then
        local gt = safe(function() return getGameTime() end, nil)
        if gt then return tonumber(safe(function() return gt:getWorldAgeHours() end, 0)) or 0 end
    end
    return 0
end

local function getMemory()
    local memory
    if ModData and type(ModData.getOrCreate) == "function" then
        memory = safe(function() return ModData.getOrCreate(MEMORY_KEY) end, nil)
    end
    if type(memory) ~= "table" then
        CC.fallbackMemory = CC.fallbackMemory or {}
        memory = CC.fallbackMemory
    end
    memory.pairs = type(memory.pairs) == "table" and memory.pairs or {}
    return memory
end

local function transmit()
    if ModData and type(ModData.transmit) == "function" then
        safe(function() ModData.transmit(MEMORY_KEY) end, nil)
    end
end

S.seed = tonumber(S.seed) or 37
local function rand(n)
    if n <= 1 then return 1 end
    if type(ZombRand) == "function" then
        local val = safe(function() return ZombRand(n) end, nil)
        if type(val) == "number" and val >= 0 and val < n then
            return math.floor(val) + 1
        end
    end
    -- The Kahlua runtime does not reliably provide math.random().
    S.seed = (S.seed * 16807) % 2147483647
    return (math.floor(S.seed) % n) + 1
end

local function activePlayer()
    if type(getPlayer) == "function" then
        local p = safe(function() return getPlayer() end, nil)
        if p then return p end
    end
    if type(getSpecificPlayer) == "function" then
        return safe(function() return getSpecificPlayer(0) end, nil)
    end
    return nil
end

local function getVehicle(actor)
    return actor and safe(function() return actor:getVehicle() end, nil) or nil
end

local function pairAndRoles()
    local identity = WolfBond.BondIdentity
    local pd = WolfBond.PairedDialogue
    local pair = identity and type(identity.getActivePairRecord) == "function"
        and safe(function() return identity.getActivePairRecord() end, nil) or nil
    local player = activePlayer()
    if not pair or not player or not pd or type(pd.resolveSpeaker) ~= "function" then
        return nil, nil, nil, nil, nil
    end
    local a = safe(function() return pd.resolveSpeaker(pair, "spouseA") end, nil)
    local b = safe(function() return pd.resolveSpeaker(pair, "spouseB") end, nil)
    if not a or not b or a == b then return nil, nil, nil, nil, nil end
    local other, otherRole, playerRole
    if a == player then
        other, otherRole, playerRole = b, "spouseB", "spouseA"
    elseif b == player then
        other, otherRole, playerRole = a, "spouseA", "spouseB"
    else
        return nil, nil, nil, nil, nil
    end
    local vehicle = getVehicle(player)
    if not vehicle or getVehicle(other) ~= vehicle then
        return nil, nil, nil, nil, nil
    end
    return pair, player, other, otherRole, playerRole
end

local function pairMemory(pair)
    local m = getMemory()
    local key = tostring(pair and pair.pairId or "default")
    local p = m.pairs[key]
    if type(p) ~= "table" then p = {}; m.pairs[key] = p end
    p.bag = type(p.bag) == "table" and p.bag or {}
    p.lastSong = tonumber(p.lastSong)
    p.lastSongAt = tonumber(p.lastSongAt) or -100000
    p.lastImpactAt = tonumber(p.lastImpactAt) or -100000
    p.lastImpactKind = p.lastImpactKind or ""
    return p
end

local function nextSong(p)
    local bag = p.bag
    local valid, seen = true, {}
    for i = 1, #bag do
        local v = tonumber(bag[i])
        if not v or v ~= math.floor(v) or v < 1 or v > #DUETS or seen[v] then
            valid = false
            break
        end
        seen[v] = true
    end
    if not valid then bag = {} end
    if #bag == 0 then
        bag = {}
        for i = 1, #DUETS do bag[i] = i end
        for i = #bag, 2, -1 do
            local j = rand(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        if #bag > 1 and bag[1] == p.lastSong then
            local pos = 1 + rand(#bag - 1)
            bag[1], bag[pos] = bag[pos], bag[1]
        end
    end
    p.bag = bag
    local idx = table.remove(bag, 1)
    return idx, DUETS[idx]
end

local function canSpeak(forImpact)
    if CC.enabled == false then return false, "disabled" end
    local cfg = WolfBond.Config or {}
    if cfg.pairedDialogueEnabled == false or cfg.chatterFrameworkEnabled == false then
        return false, "dialogue_disabled"
    end
    local pair, player, spouse, spouseRole, playerRole = pairAndRoles()
    if not pair then return false, "not_both_in_same_vehicle" end
    local pd, cf = WolfBond.PairedDialogue, WolfBond.ChatterFramework
    if not pd or type(pd.registerScene) ~= "function" or not cf
        or type(cf.playScene) ~= "function" then
        return false, "missing_framework"
    end
    if pd.isDialogueBusy and safe(function() return pd.isDialogueBusy() end, true) then
        return false, "dialogue_busy"
    end
    if pd.isPassiveOrderSpeechSuspended
        and safe(function() return pd.isPassiveOrderSpeechSuspended() end, true) then
        return false, "passive_suspended"
    end
    if pd.isSceneProximityOk
        and not safe(function() return pd.isSceneProximityOk(pair) end, false) then
        return false, "spouse_not_near"
    end
    local care = WolfBond.PartnerCare and WolfBond.PartnerCare.state
    if care and care.active == true then return false, "care_active" end
    local home = TDDUPHousehold and TDDUPHousehold.state
    if home and home.active == true then return false, "household_active" end

    local veh = getVehicle(player)
    if not forImpact then
        local speed = tonumber(safe(function()
            return veh:getCurrentSpeedKmHour()
        end, 0)) or 0
        if math.abs(speed) < MIN_SING_SPEED_KMH then
            return false, "not_driving"
        end
        local driver = safe(function() return veh:getDriver() end, nil)
        if driver ~= player and driver ~= spouse then
            return false, "no_pair_driver"
        end
    end
    return true, "ready", pair, player, spouseRole, playerRole
end

local function queue(kind, exchange, severity, opts)
    opts = opts or {}
    local ready, reason, pair, player, otherRole, playerRole = canSpeak(opts.impact == true)
    if not ready then return false, reason end
    if type(exchange) ~= "table" then return false, "missing_exchange" end
    local pd, cf = WolfBond.PairedDialogue, WolfBond.ChatterFramework
    local lines = {}
    for i = 1, #exchange do
        -- Keep the authored lyric unchanged in memory; decorate only the displayed
        -- text of an actual sung duet (not car chatter or song-title memories).
        local displayedText = exchange[i]
        if opts.singing == true then
            displayedText = "♪ " .. tostring(displayedText or "") .. " ♪"
        end
        lines[i] = {
            speaker = i % 2 == 1 and otherRole or playerRole,
            text = displayedText,
        }
    end
    local sceneId = "tddup_car_chatter_" .. tostring(kind)
    local scene = {
        category = "vehicle_travel",
        subcategory = kind,
        source = "TDDUP_CarChatter_v1.1.37",
        severity = severity or 1,
        adultPartnerOnly = true,
        familyCareAllowed = false,
        oncePerPair = false,
        cooldownMinutes = 0,
        ideaCooldownMinutes = 0,
        timingMode = "fixed",
        startDelayTicks = opts.impact and 25 or 55,
        lineSpacingTicks = opts.impact and 170 or 300,
        pauseAfter = opts.impact and 100 or 180,
        lines = lines,
    }
    if safe(function() return pd.registerScene(sceneId, scene) end, false) ~= true then
        return false, "register_failed"
    end
    local ok, didPlay, why = pcall(cf.playScene, sceneId, {
        pairRecord = pair, clearExisting = false,
        startDelayTicks = opts.impact and 25 or 55,
    })
    if not ok then return false, "play_error:" .. tostring(didPlay) end
    if didPlay ~= true then return false, tostring(why) end
    return true, "queued", pair
end

function CC.trySong(manual)
    local pair, player = pairAndRoles()
    if not pair then return false, "not_both_in_same_vehicle" end
    local m = pairMemory(pair)
    local h = nowHours()
    if manual ~= true and h - (tonumber(S.lastImpactObservedAt) or -100000) < 0.5 then
        return false, "post_impact_quiet"
    end
    if manual ~= true and h - m.lastSongAt < SONG_COOLDOWN_HOURS then
        return false, "song_cooldown"
    end
    -- Leave plenty of space for the normal vehicle / family chatter systems.
    if manual ~= true and rand(100) > 55 then return false, "not_selected" end
    local idx, song = nextSong(m)
    local ok, why = queue("road_duet", song.lines, 1, {singing = song.sung == true})
    if not ok then
        table.insert(m.bag, 1, idx)
        log("song_block=" .. tostring(why))
        return false, why
    end
    m.lastSongAt = h
    m.lastSong = idx
    transmit()
    log("song=" .. tostring(song.key) .. " title=" .. song.title)
    return true, song.title
end

function CC.reportImpact(kind, vehicle, opts)
    opts = opts or {}
    kind = tostring(kind or "impact")
    if not IMPACT_LINES[kind] then return false, "unknown_impact" end
    local pair, player = pairAndRoles()
    if not pair then return false, "not_both_in_same_vehicle" end
    if vehicle and getVehicle(player) ~= vehicle then
        return false, "not_our_vehicle"
    end
    local m = pairMemory(pair)
    local h = nowHours()
    if opts.manual ~= true and h - m.lastImpactAt < IMPACT_COOLDOWN_HOURS then
        return false, "impact_cooldown"
    end
    local idx = rand(#IMPACT_LINES[kind])
    local ok, why = queue("impact_" .. kind, IMPACT_LINES[kind][idx], kind == "crash" and 4 or 3, {impact=true})
    if not ok then
        log("impact_block kind=" .. kind .. " reason=" .. tostring(why))
        return false, why
    end
    m.lastImpactAt = h
    m.lastImpactKind = kind
    transmit()
    log("impact=" .. kind .. " queued")
    return true, "queued"
end

-- A crash during an existing conversation is deferred briefly, never
-- allowed to seize ownership of another module's active speech.
function CC.observeImpact(kind, vehicle)
    local pair, player = pairAndRoles()
    if not pair then return false, "not_both_in_same_vehicle" end
    if vehicle and getVehicle(player) ~= vehicle then return false, "not_our_vehicle" end
    S.lastImpactObservedAt = nowHours()
    local ok, why = CC.reportImpact(kind, vehicle)
    if not ok and (why == "dialogue_busy" or why == "global_quiet"
        or why == "passive_suspended") then
        S.pendingImpact = {
            kind = kind, vehicle = vehicle,
            expiresAt = nowHours() + 0.12, -- 7.2 game minutes
        }
        log("impact pending kind=" .. tostring(kind) .. " reason=" .. tostring(why))
    end
    return ok, why
end

-- Explicit API for collision providers that *know* a vehicle hit a zombie.
-- No false positive classification from vehicle damage alone.
function CC.reportZombieHit(vehicle, zombie)
    if not vehicle or not zombie then return false, "missing_vehicle_or_zombie" end
    return CC.observeImpact("zombie", vehicle)
end

-- Safe game-facing bridge name for optional integrations.
TDDUPVehicleChatter_ReportZombieHit = function(vehicle, zombie)
    return CC.reportZombieHit(vehicle, zombie)
end

-- Vanilla: this signal explicitly indicates a local occupant injured in a crash.
function CC.onPlayerGetDamage(actor, damageType, amount)
    if tostring(damageType or "") ~= "CARCRASHDAMAGE" then return end
    local player = activePlayer()
    if not player or actor ~= player or not getVehicle(player) then return end
    CC.observeImpact("crash", getVehicle(player))
end

-- Vanilla: the car gained a damage overlay. This is NOT necessarily a zombie hit.
function CC.onVehicleDamageTexture(driver)
    local player = activePlayer()
    if not player or not driver or driver ~= player then return end
    local vehicle = getVehicle(player)
    if not vehicle then return end
    local speed = math.abs(tonumber(safe(function()
        return vehicle:getCurrentSpeedKmHour()
    end, 0)) or 0)
    if speed < 3 then return end
    CC.observeImpact("impact", vehicle)
end

-- Optional third-party Vehicle Events API. A part condition reduction is not
-- proof of hitting a zombie. We only speak in generic 'impact' language.
function CC.onVehiclePartConditionChanged(player, part, newCondition, oldCondition)
    local controlled = activePlayer()
    if not player or player ~= controlled or not part then return end
    local vehicle = safe(function() return part:getVehicle() end, nil)
    if not vehicle or getVehicle(controlled) ~= vehicle then return end
    local speed = math.abs(tonumber(safe(function()
        return vehicle:getCurrentSpeedKmHour()
    end, 0)) or 0)
    local current, prior = tonumber(newCondition), tonumber(oldCondition)
    if speed < 5 or not current or not prior then return end
    if prior - current < GENERIC_IMPACT_MIN_LOSS then return end
    CC.observeImpact("impact", vehicle)
end

function CC.installOptionalEvents()
    if S.vehicleEventsInstalled == true then return true end
    local event = Events and Events.VehicleEvents_OnPlayerVehiclePartConditionChanged or nil
    if not event or type(event.Add) ~= "function" then return false end
    local ok = safe(function()
        event.Add(CC.onVehiclePartConditionChanged)
        return true
    end, false)
    if ok then
        S.vehicleEventsInstalled = true
        log("optional Vehicle Events API listener active")
    end
    return ok
end

function CC.onTenMinutes()
    if CC.enabled ~= false then CC.trySong(false) end
end

function CC.onMinute()
    if S.vehicleEventsInstalled ~= true then CC.installOptionalEvents() end
    local pending = S.pendingImpact
    if not pending then return end
    if nowHours() > (tonumber(pending.expiresAt) or 0) then
        S.pendingImpact = nil
        log("pending impact expired")
        return
    end
    local ok, why = CC.reportImpact(pending.kind, pending.vehicle)
    if ok or (why ~= "dialogue_busy" and why ~= "global_quiet"
        and why ~= "passive_suspended") then
        S.pendingImpact = nil
    end
end

function CC.status()
    local pair, player, spouse = pairAndRoles()
    local speed = 0
    if player and getVehicle(player) then
        speed = tonumber(safe(function()
            return getVehicle(player):getCurrentSpeedKmHour()
        end, 0)) or 0
    end
    local m = pair and pairMemory(pair) or nil
    local str = "v1.1.37 ready=" .. tostring(pair ~= nil)
        .. " bothSeated=" .. tostring(spouse ~= nil)
        .. " speed=" .. tostring(speed)
        .. " optionalVehicleEvents=" .. tostring(S.vehicleEventsInstalled == true)
        .. " lastSong=" .. tostring(m and m.lastSong)
        .. " lastImpact=" .. tostring(m and m.lastImpactKind)
    print("[TDDUP CarChatter] " .. str)
    return str
end

TDDUPCarChatter_Status = CC.status
TDDUPCarChatter_TestSong = function() return CC.trySong(true) end
TDDUPCarChatter_TestCrash = function()
    return CC.reportImpact("crash", nil, {manual=true})
end
TDDUPCarChatter_TestImpact = function()
    return CC.reportImpact("impact", nil, {manual=true})
end
TDDUPCarChatter_TestZombie = function()
    return CC.reportImpact("zombie", nil, {manual=true})
end

if Events then
    if Events.EveryTenMinutes and type(Events.EveryTenMinutes.Add) == "function" then
        Events.EveryTenMinutes.Add(CC.onTenMinutes)
    end
    if Events.OnPlayerGetDamage and type(Events.OnPlayerGetDamage.Add) == "function" then
        Events.OnPlayerGetDamage.Add(CC.onPlayerGetDamage)
    end
    if Events.OnVehicleDamageTexture and type(Events.OnVehicleDamageTexture.Add) == "function" then
        Events.OnVehicleDamageTexture.Add(CC.onVehicleDamageTexture)
    end
    if Events.OnGameStart and type(Events.OnGameStart.Add) == "function" then
        Events.OnGameStart.Add(CC.installOptionalEvents)
    end
    if Events.EveryOneMinute and type(Events.EveryOneMinute.Add) == "function" then
        Events.EveryOneMinute.Add(CC.onMinute)
    end
end
CC.installOptionalEvents()
CC._registered = true
print("[TDDUP CarChatter v1.1.37] loaded: driving duets + vanilla crash + optional generic impact, no OnTick")
