LLMRecent = LLMRecent or {}
LLMRecent.FILE = "recent.txt"
LLMRecent.EVENTS_FILE = "recent-events.txt"
LLMRecent.MAX_STORED = 100
LLMRecent.EVENT_KINDS = {}

LLMRecent.PROMOTE = {
    day_summary = { tag = "day", weight = 2, mode = "every", legend = "day = a day's activity summary." },
    job_first = { tag = "job", weight = 6, mode = "job", legend = "job = first time a job kind finished." },
    first_fight = { tag = "first:fight", weight = 8, mode = "once", legend = "fight = first fight and its outcome." },
    first_kill = { tag = "first:kill", weight = 7, mode = "once", legend = "kill = first confirmed kill." },
    place = { tag = "first:place", weight = 6, mode = "place", legend = "place = first visit to a place." },
    city = { tag = "first:city", weight = 6, mode = "city", legend = "city = first visit to a city." },
    home_set = { tag = "home", weight = 9, mode = "home", legend = "home = home established." },
    meet = { tag = "first:meet", weight = 8, mode = "once", legend = "meet = first meeting." },
    gift = { tag = "first:gift", weight = 8, mode = "once", legend = "gift = first gift and the reaction it earned." },
    heal = { tag = "first:heal", weight = 8, mode = "once", legend = "heal = first time you treated the player." },
}

LLMRecent.SCHEMA = {
    fight_end = {
        legend = "fight_end = outcome + place.",
        fields = {
            place = "at <place>",
            nearbyThreats = "nearbyThreats = zombies within 8 tiles at the busiest moment",
            targetDist = "targetDist = tiles to the gun target",
            aimOnly = "aimOnly = no shots fired",
            shots = "shots = rounds fired",
            hitEvents = "hitEvents = hit events (pellets/multi-target)",
            kills = "kills = confirmed kills",
            playerHit = "playerHit = the player was hurt (omitted when not)",
        },
    },
    fight_at = { legend = "fight_at = fight end location (legacy)." },
    kills = { legend = "kills = confirmed kills." },
    horde = { legend = "horde = zombies nearby." },
    place = { legend = "place = first visit; (area) = resolved by area; (building) = named building." },
    place_again = { legend = "place_again = re-entry after a gap." },
    city = { legend = "city = first visit to a city." },
    city_again = { legend = "city_again = re-entry to a city." },
    home = { legend = "home = returned/at home + hours." },
    storage = { legend = "storage = mark/unmark + place." },
    job_start = { legend = "job_start = job + target (+ together = with the player)." },
    job_end = { legend = "job_end = job + outcome; done/fail only when non-zero." },
    job_cancel = { legend = "job_cancel = job + reason." },
    deposit = { legend = "deposit = destination (home/storage) + item names." },
    loot = { legend = "loot = source (player/floor/body/container/area) + item names; area adds a total." },
    chore_end = { legend = "chore_end = chore + result." },
    chore_abort = { legend = "chore_abort = chore." },
    chore_stop = { legend = "chore_stop = chore." },
    chore_fail = { legend = "chore_fail = chore + reason + count." },
    chore_blacklist = { legend = "chore_blacklist = reason." },
    fetch = { legend = "fetch = source + item." },
    health_step = { legend = "health_step = care step." },
    wound = { legend = "wound = type + body part." },
    heal = { legend = "heal = number of wounds treated." },
    wash = { legend = "wash = kind + count." },
    sleep = { legend = "sleep = bed." },
    exercise = { legend = "exercise = done." },
    gift = { legend = "gift = gift pool + friendship gain + romance gain." },
    receive = { legend = "receive = source + item." },
    dress = { legend = "dress = outfit." },
    equip = { legend = "equip = item." },
    reload = { legend = "reload = gun + rounds." },
    mag_care = { legend = "mag_care = mode + magazine." },
    meet = { legend = "meet = met at coordinates." },
    carry_drop = { legend = "carry_drop = item." },
    drop = { legend = "drop = item." },
    wear = { legend = "wear = item." },
    unwear = { legend = "unwear = item." },
    gear = { legend = "gear = attach/detach slot + item." },
    transmog = { legend = "transmog = outfit." },
    car = { legend = "car = player vehicle in/out." },
    player_hurt = { legend = "player_hurt = health." },
    player_dead = { legend = "player_dead = place." },
    climb_tall_start = { legend = "climb_tall_start = height." },
    climb_tall_done = { legend = "climb_tall_done = done." },
    affection = { legend = "affection = moment." },
    device = { legend = "device = tv/radio + room." },
    car_enter = { legend = "car_enter = companion enters a car; seat + reason." },
    car_exit = { legend = "car_exit = companion leaves a car; seat + reason." },
    car_stop = { legend = "car_stop = companion car action stopped; seat + reason." },
    car_door = { legend = "car_door = door closed or locked." },
    car_task = { legend = "car_task = companion car task." },
    car_task_done = { legend = "car_task_done = companion car task done." },
    car_seat = { legend = "car_seat = seat change." },
    car_mechanic = { legend = "car_mechanic = repair." },
    car_crash = { legend = "car_crash = crash." },
    car_hurt = { legend = "car_hurt = damage." },
    car_health = { legend = "car_health = health." },
    car_greet = { legend = "car_greet = greeting." },
    car_ahead = { legend = "car_ahead = road ahead." },
    car_horde = { legend = "car_horde = zombies." },
    car_zombie = { legend = "car_zombie = zombie." },
    car_fuel = { legend = "car_fuel = fuel." },
    car_engine = { legend = "car_engine = engine." },
    car_light = { legend = "car_light = lights." },
    car_radio = { legend = "car_radio = radio." },
    car_weather = { legend = "car_weather = weather." },
    car_state = { legend = "car_state = state." },
    car_eating = { legend = "car_eating = eating." },
    car_drinking = { legend = "car_drinking = drinking." },
    car_animal = { legend = "car_animal = animal." },
    car_fast = { legend = "car_fast = speed." },
    car_reckless = { legend = "car_reckless = driving." },
    car_roadkill = { legend = "car_roadkill = roadkill." },
    car_lightning = { legend = "car_lightning = lightning." },
    horse = { legend = "horse = mount/dismount." },
    home_set = { legend = "home_set = home or corpse pile set." },
    order = { legend = "order = player order (follow/wait/rest/home/keep/combat/rename/bed)." },
    deposit_fail = { legend = "deposit_fail = why a deposit could not start." },
    loot_full = { legend = "loot_full = inventory full or truncated." },
}

LLMRecent.FIELD_ORDER = { "place", "nearbyThreats", "targetDist", "aimOnly", "shots", "hitEvents", "kills", "playerHit" }

LLMRecent.LEGEND_ORDER = {
    "receive", "fetch", "place", "place_again", "fight_end", "job_start", "job_end",
    "loot", "deposit", "car", "car_enter", "car_exit", "car_door", "car_stop",
    "gear", "horse", "home_set", "order", "deposit_fail", "loot_full",
    "wound", "sleep", "meet", "device", "storage", "wash", "home",
    "climb_tall_start", "climb_tall_done",
}

for kind, _ in pairs(LLMRecent.SCHEMA) do
    LLMRecent.EVENT_KINDS[kind] = true
end

local function hex(text)
    local ok, out = pcall(BridgeChat.toHex, tostring(text))
    if ok and type(out) == "string" then return out end
    return ""
end

local function unhex(text)
    local ok, out = pcall(BridgeChat.fromHex, tostring(text))
    if ok and type(out) == "string" then return out end
    return ""
end

local function worldAge()
    local h = 0
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return tonumber(h) or 0
end

local function ensureStore()
    if LLMStore == nil then return false end
    if LLMStore.dir == nil and type(LLMStore.init) == "function" then
        pcall(LLMStore.init)
    end
    return LLMStore.dir ~= nil
end

local function appendRecord(file, kind, text, max)
    if LLMStore == nil then return end
    if max ~= nil and max <= 0 then return end
    if not ensureStore() then return end
    if #text > 300 then text = string.sub(text, 1, 300) end
    local age = worldAge()
    local stamp = "?"
    if type(LLMStore.stamp) == "function" then
        local ok, s = pcall(LLMStore.stamp)
        if ok and type(s) == "string" and s ~= "" then stamp = s end
    end
    local line = "rec|" .. tostring(age) .. "|" .. stamp .. "|" .. tostring(kind) .. "|" .. hex(text)
    pcall(LLMStore.appendLine, file, line)
    local lines = LLMStore.readLines(file)
    local cap = max or LLMRecent.MAX_STORED
    if #lines > cap then
        local keep = {}
        local start = #lines - cap + 1
        for i = start, #lines do keep[#keep + 1] = lines[i] end
        LLMStore.writeLines(file, keep)
    end
end

local function firstToken(text)
    if type(text) ~= "string" then return "job" end
    return string.match(text, "^([%w_]+)") or "job"
end

local function placeKey(text)
    local s = tostring(text or "")
    local name = string.match(s, "^first%s+(.-)%s+%(%a+%)$")
    if name == nil then name = string.match(s, "^first%s+(.+)$") end
    if name == nil or name == "" then name = s end
    if name == "" then name = "place" end
    return name
end

local function camelWords(text)
    local s = tostring(text or "")
    s = string.gsub(s, "(%l)(%u)", "%1 %2")
    s = string.gsub(s, "_", " ")
    return string.lower(s)
end

local GIFT_LABEL = {
    ReceiveTreat = "a treat",
    ReceiveFun = "something fun",
    ReceiveTeddy = "a teddy bear",
    ReceiveMemento = "a memento",
    ReceiveJewelry = "jewelry",
    ReceiveHairCare = "hair care",
    ReceiveMakeup = "makeup",
    ReceivePerfume = "perfume",
    ReceiveCologne = "cologne",
    ReceiveRead = "a readable item",
}

local JOB_LABEL = {
    washSink = "washing the sink",
    chopTree = "chopping a tree",
    cleanUp = "cleaning up",
    lootArea = "looting the area",
    deposit = "storing items",
    fillWater = "filling water",
    fillPetrol = "filling petrol",
    emptyFluid = "emptying fluid",
    pryDoor = "prying a door",
    shower = "showering",
    bath = "bathing",
    harvestCrops = "harvesting crops",
    digFurrows = "digging furrows",
    sowSeeds = "sowing seeds",
    fertilizePlants = "fertilizing plants",
    tendCrops = "tending crops",
    climbLadder = "climbing a ladder",
    read = "reading",
    brushTeeth = "brushing teeth",
    smoke = "smoking",
    eat = "eating",
    petAnimals = "petting animals",
    tendAnimals = "tending animals",
    fillTroughs = "filling troughs",
    animalCare = "caring for animals",
    openDoors = "opening doors",
    closeDoors = "closing doors",
    openWindows = "opening windows",
    closeWindows = "closing windows",
    openCurtains = "opening curtains",
    closeCurtains = "closing curtains",
    lightsOn = "turning lights on",
    lightsOff = "turning lights off",
    sit = "sitting",
    lay = "lying down",
    exercise = "exercising",
    roam = "roaming",
    moveCorpses = "moving corpses",
    smashWindow = "smashing a window",
}

local OUTCOME_LABEL = {
    none = "finished",
    done = "completed",
    partial = "partly completed",
    blocked = "blocked",
    cancelled = "cancelled",
}

local function formatGift(text)
    local pool, df, dr = string.match(text, "^(%S+)%s+([%-%d]+)%s+([%-%d]+)$")
    if pool == nil then return "first gift." end
    local label = GIFT_LABEL[pool] or camelWords(pool)
    local f = tonumber(df) or 0
    local r = tonumber(dr) or 0
    return "first gift was " .. label .. " (+" .. tostring(f) .. " friendship, +" .. tostring(r) .. " romance)."
end

local function formatPlace(text)
    local name, kind = string.match(text, "^first%s+(.-)%s+%((%a+)%)$")
    if name == nil then return "first visit to " .. tostring(text) .. "." end
    if kind == "area" then return "first visit to " .. name .. ", resolved by area." end
    if kind == "building" then return "first visit to " .. name .. ", named building." end
    return "first visit to " .. name .. "."
end

local function formatJob(text)
    local kind, outcome = string.match(text, "^(%S+)%s+(%S+)")
    if kind == nil then return "first job." end
    local label = JOB_LABEL[kind] or camelWords(kind)
    local word = OUTCOME_LABEL[outcome] or tostring(outcome)
    local done = tonumber(string.match(text, "done (%d+)")) or 0
    local fail = tonumber(string.match(text, "fail (%d+)")) or 0
    local counts = ""
    if done > 0 or fail > 0 then
        local bits = {}
        if done > 0 then bits[#bits + 1] = tostring(done) .. " done" end
        if fail > 0 then bits[#bits + 1] = tostring(fail) .. " failed" end
        counts = ", " .. table.concat(bits, ", ")
    end
    return "first time " .. label .. " (" .. word .. counts .. ")."
end

local function formatFight(text)
    local mode, dur = string.match(text, "^(%S+)%s+(%d+)s")
    local bits = {}
    if mode ~= nil then bits[#bits + 1] = mode .. " " .. dur .. "s" end
    local nearby = tonumber(string.match(text, "nearbyThreats (%d+)"))
    if nearby ~= nil then bits[#bits + 1] = tostring(nearby) .. " nearby threats" end
    local dist = tonumber(string.match(text, "targetDist ([%d%.]+)"))
    if dist ~= nil then bits[#bits + 1] = string.format("target %.0fm", dist) end
    if string.find(text, "aimOnly", 1, true) ~= nil then bits[#bits + 1] = "aimed only" end
    local shots = tonumber(string.match(text, "shots (%d+)"))
    if shots ~= nil then bits[#bits + 1] = tostring(shots) .. " shots" end
    local hits = tonumber(string.match(text, "hitEvents (%d+)"))
    if hits ~= nil then bits[#bits + 1] = tostring(hits) .. " hits" end
    local kills = tonumber(string.match(text, "kills (%d+)"))
    if kills ~= nil then bits[#bits + 1] = tostring(kills) .. " kills" end
    if string.find(text, "playerHit", 1, true) ~= nil then bits[#bits + 1] = "player hit" end
    local place = string.match(text, " at (.+)$")
    if place ~= nil then bits[#bits + 1] = "at " .. place end
    if #bits == 0 then return "first fight." end
    return "first fight: " .. table.concat(bits, ", ") .. "."
end

local function formatKill(text)
    return "first kill."
end

local function formatCity(text)
    return "first visit to the city of " .. tostring(text) .. "."
end

local function formatHome(text)
    return "home established."
end

local function formatMeet(text)
    local x, y = string.match(text, "met at ([%-%d]+),([%-%d]+)")
    if x ~= nil and y ~= nil then
        local label = nil
        if BridgeCallout ~= nil and type(BridgeCallout.cityAt) == "function" then
            local box = nil
            pcall(function() box = BridgeCallout.cityAt(tonumber(x), tonumber(y)) end)
            if box ~= nil and box.label ~= nil then label = tostring(box.label) end
        end
        if label ~= nil then return "first meeting near " .. label .. "." end
        return "first meeting at " .. x .. "," .. y .. "."
    end
    return "first meeting."
end

local function formatHeal(text)
    local n = tonumber(text) or 0
    if n == 1 then return "first heal, treated 1 wound." end
    return "first heal, treated " .. tostring(n) .. " wounds."
end

local function formatDay(text)
    return tostring(text) .. "."
end

function LLMRecent.formatMemory(m)
    if type(m) ~= "table" then return nil end
    local tag = tostring(m.tag or "")
    local text = tostring(m.text or "")
    local stamp = tostring(m.stamp or ("D" .. tostring(m.day or 0)))
    local kind, sentence
    if tag == "first:gift" then
        kind, sentence = "gift", formatGift(text)
    elseif tag == "first:fight" then
        kind, sentence = "fight", formatFight(text)
    elseif tag == "first:kill" then
        kind, sentence = "kill", formatKill(text)
    elseif tag == "home" then
        kind, sentence = "home", formatHome(text)
    elseif tag == "first:meet" then
        kind, sentence = "meet", formatMeet(text)
    elseif tag == "first:heal" then
        kind, sentence = "heal", formatHeal(text)
    elseif tag == "day" then
        kind = "day"
        local d = string.match(text, "^Day (%d+):")
        if d ~= nil then stamp = "D" .. d end
        sentence = formatDay(text)
    elseif string.sub(tag, 1, 12) == "first:place:" then
        kind, sentence = "place", formatPlace(text)
    elseif string.sub(tag, 1, 11) == "first:city:" then
        kind, sentence = "city", formatCity(text)
    elseif string.sub(tag, 1, 4) == "job:" then
        kind, sentence = "job", formatJob(text)
    else
        kind, sentence = "memory", text
    end
    if type(sentence) ~= "string" or sentence == "" then sentence = text end
    return stamp .. " " .. kind .. ": " .. sentence
end

function LLMRecent.add(kind, text)
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return end
    if LLMConfig.get("enabled") ~= true then return end
    if type(text) ~= "string" or text == "" then return end
    local promote = LLMRecent.PROMOTE[kind]
    if promote ~= nil and LLMStore ~= nil and type(LLMStore.addMemory) == "function"
            and type(LLMStore.addMemoryOnce) == "function" then
        if promote.mode == "every" then
            LLMStore.addMemory(promote.tag, promote.weight, text)
        elseif promote.mode == "once" then
            LLMStore.addMemoryOnce(promote.tag, promote.weight, text)
        elseif promote.mode == "job" then
            LLMStore.addMemoryOnce("job:" .. firstToken(text), promote.weight, text)
        elseif promote.mode == "place" then
            LLMStore.addMemoryOnce("first:place:" .. placeKey(text), promote.weight, text)
        elseif promote.mode == "city" then
            LLMStore.addMemoryOnce("first:city:" .. tostring(text), promote.weight, text)
        elseif promote.mode == "home" then
            if text == "home" then LLMStore.addMemoryOnce("home", promote.weight, text) end
        end
    end
    if kind == "day_summary" or kind == "job_first" or kind == "first_fight" or kind == "first_kill" then
        return
    end
    if LLMRecent.EVENT_KINDS[kind] == true then return LLMRecent.addEvent(kind, text) end
    appendRecord(LLMRecent.FILE, kind or "line", text, LLMRecent.MAX_STORED)
end

function LLMRecent.read()
    local out = {}
    if LLMStore == nil then return out end
    local lines = LLMStore.readLines(LLMRecent.FILE)
    local now = worldAge()
    local hours = 2
    if LLMConfig ~= nil and type(LLMConfig.get) == "function" then
        hours = tonumber(LLMConfig.get("recentSpeechHours")) or 2
    end
    local dropped = false
    for i = 1, #lines do
        local age, stamp, kind, body = string.match(lines[i], "^rec|([^|]*)|([^|]*)|([^|]*)|(.*)$")
        if age ~= nil then
            local a = tonumber(age) or 0
            if now - a > hours then
                dropped = true
            else
                out[#out + 1] = { age = a, stamp = stamp, kind = kind, text = unhex(body), raw = lines[i] }
            end
        else
            dropped = true
        end
    end
    if dropped then
        local keep = {}
        for i = 1, #out do keep[#keep + 1] = out[i].raw end
        LLMStore.writeLines(LLMRecent.FILE, keep)
    end
    table.sort(out, function(a, b) return a.age > b.age end)
    return out
end

function LLMRecent.buildBlock()
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return nil end
    local count = tonumber(LLMConfig.get("recentSpeechCount")) or 0
    if count <= 0 then return nil end
    local list = LLMRecent.read()
    if #list == 0 then return nil end
    local lines = {}
    lines[#lines + 1] = "[RECENTLY SAID]"
    lines[#lines + 1] = "These are things you've said recently through automated in-game scripts. This is you reacting and responding to the environment, the player, and threats."
    for i = 1, math.min(count, #list) do
        lines[#lines + 1] = "[" .. tostring(list[i].stamp) .. "] \"" .. tostring(list[i].text) .. "\""
    end
    return table.concat(lines, "\n")
end

function LLMRecent.addEvent(kind, text)
    if LLMStore == nil then return end
    local max = tonumber(LLMConfig.get("recentEventMax")) or 50
    if max <= 0 then return end
    appendRecord(LLMRecent.EVENTS_FILE, kind, text, max)
end

function LLMRecent.readEvents()
    local out = {}
    if LLMStore == nil then return out end
    local lines = LLMStore.readLines(LLMRecent.EVENTS_FILE)
    local now = worldAge()
    local hours = 8
    if LLMConfig ~= nil and type(LLMConfig.get) == "function" then
        hours = tonumber(LLMConfig.get("recentEventHours")) or 8
    end
    local dropped = false
    for i = 1, #lines do
        local age, stamp, kind, body = string.match(lines[i], "^rec|([^|]*)|([^|]*)|([^|]*)|(.*)$")
        if age ~= nil then
            local a = tonumber(age) or 0
            if now - a > hours then
                dropped = true
            else
                out[#out + 1] = { age = a, stamp = stamp, kind = kind, text = unhex(body), raw = lines[i] }
            end
        else
            dropped = true
        end
    end
    if dropped then
        local keep = {}
        for i = 1, #out do keep[#keep + 1] = out[i].raw end
        LLMStore.writeLines(LLMRecent.EVENTS_FILE, keep)
    end
    table.sort(out, function(a, b) return a.age > b.age end)
    return out
end

local function hasToken(text, token)
    if type(text) ~= "string" or type(token) ~= "string" or token == "" then return false end
    local start = 1
    while true do
        local i, j = string.find(text, token, start, true)
        if i == nil then return false end
        local before = i > 1 and string.sub(text, i - 1, i - 1) or ""
        local after = string.sub(text, j + 1, j + 1)
        local bw = before == "" or string.find(before, "[%w_]") == nil
        local aw = after == "" or string.find(after, "[%w_]") == nil
        if bw and aw then return true end
        start = j + 1
    end
end

local function fieldToken(frag)
    if type(frag) ~= "string" then return nil end
    return string.match(frag, "^([%a_]+)")
end

function LLMRecent.buildEventBlock()
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return nil end
    local max = tonumber(LLMConfig.get("recentEventMax")) or 50
    if max <= 0 then return nil end
    local list = LLMRecent.readEvents()
    if #list == 0 then return nil end
    local present = {}
    local bodies = {}
    for i = 1, #list do
        present[list[i].kind] = true
        bodies[i] = tostring(list[i].text)
    end
    local window = table.concat(bodies, "\n")
    local lines = { "[RECENT EVENTS]", "Newest first." }
    local schema = LLMRecent.SCHEMA or {}
    local order = LLMRecent.LEGEND_ORDER or {}
    local fieldOrder = LLMRecent.FIELD_ORDER or {}
    local seen = {}
    local function emit(kind)
        if seen[kind] or not present[kind] then return end
        seen[kind] = true
        local entry = schema[kind]
        if entry == nil then return end
        local parts = {}
        if entry.legend ~= nil then parts[#parts + 1] = entry.legend end
        if entry.fields ~= nil then
            local frags = {}
            for _, key in ipairs(fieldOrder) do
                local frag = entry.fields[key]
                if frag ~= nil then
                    local token = fieldToken(frag)
                    if token ~= nil and hasToken(window, token) then frags[#frags + 1] = frag end
                end
            end
            if #frags > 0 then parts[#parts + 1] = table.concat(frags, ". ") .. "." end
        end
        if #parts > 0 then lines[#lines + 1] = table.concat(parts, " ") end
    end
    for _, kind in ipairs(order) do emit(kind) end
    for kind, _ in pairs(present) do emit(kind) end
    for i = 1, math.min(max, #list) do
        lines[#lines + 1] = "[" .. tostring(list[i].stamp) .. "] " .. tostring(list[i].kind) .. " " .. tostring(list[i].text)
    end
    return table.concat(lines, "\n")
end

function LLMRecent.install()
    if Bridge ~= nil then
        Bridge.speechHook = LLMRecent.add
    end
end

LLMRecent.install()

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(LLMRecent.install) end)
end
