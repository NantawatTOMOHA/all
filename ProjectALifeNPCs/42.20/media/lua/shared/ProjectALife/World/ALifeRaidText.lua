require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local RaidText = {
    last = {},
    voices = { "raider", "military", "law", "other" },
    deliveries = { "foot", "car", "heli" },
    order = { "warning", "near", "arrived", "assault", "breach", "holding", "retreat", "aftermath" },
    rank = { warning = 1, near = 1, arrived = 2, assault = 3, breach = 3, holding = 3, retreat = 4, aftermath = 4 },
    tones = { warning = "info", near = "warn", arrived = "bad", assault = "bad", breach = "bad", holding = "warn",
        retreat = "info", aftermath = "info" },
    ttl = { warning = 9000, near = 9000, arrived = 11000, assault = 9000, breach = 9000, holding = 9000,
        retreat = 9000, aftermath = 10000 },
    prio = { warning = 3, near = 3, arrived = 3, assault = 3, breach = 3, holding = 3, retreat = 3, aftermath = 2 },
    byDelivery = { near = true, arrived = true },
    blocVoice = { crime = "raider", club = "raider", gang = "raider", raider = "raider", prison = "raider",
        military = "military", elite = "military", guard = "military", cordon = "military",
        law = "law", swat = "law", police = "law" },
}
ProjectALife.RaidText = RaidText

RaidText.tags = {
    warning = "RAID INCOMING",
    near = "RAID INCOMING",
    arrived = "RAID ARRIVED",
    assault = "ASSAULT",
    breach = "BREACH",
    holding = "HOLDING",
    retreat = "RAIDERS RETREAT",
    aftermath = "AFTERMATH",
}

RaidText.strip = { "INCOMING", "ARRIVED", "ASSAULT", "RESOLVED" }

RaidText.plain = {
    warning = "Raid incoming",
    near = "Raid incoming",
    arrived = "They are here",
    assault = "Under attack",
    breach = "They are breaking in",
    holding = "They are holding position",
    retreat = "They are pulling back",
    aftermath = "It is over",
}

RaidText.lines = {
    warning = {
        raider = { "A crew is getting ready to hit you", "Raiders are loading up, hours out",
            "Word is a gang wants your stuff", "A gang is gearing up for your place" },
        military = { "Soldiers are planning a hit on you", "Orders went out, a unit is coming",
            "A patrol unit has you marked", "Radio traffic, a strike on this area" },
        law = { "Officers are putting a raid together", "Law is lining up a raid on you",
            "Warrants and radios, they are coming", "Cops are gearing up to hit your place" },
        other = { "Armed locals are working up a raid", "A group nearby wants what you have",
            "Some survivors are plotting against you", "Chatter says a raid is coming" },
    },
    near = {
        raider = {
            foot = { "Boots on the road, raiders close", "Raiders closing in, get ready", "Here they come, a crew on foot" },
            car = { "Engines on the road, raiders close", "A convoy of junkers is rolling in", "Raiders by car, coming fast" },
            heli = { "A chopper is coming in loaded", "Rotors getting loud, they have air", "They have a helicopter, brace up" },
        },
        military = {
            foot = { "A unit is moving on your position", "Soldiers are closing on foot", "Boots in step, they are coming" },
            car = { "Trucks on the road, soldiers inside", "A column is rolling toward you", "Engines in formation, brace up" },
            heli = { "Rotors soon, troops aboard", "A bird is inbound with troops", "Helicopter inbound, they come in hot" },
        },
        law = {
            foot = { "Officers are closing on foot", "Flashlights and boots, law is close", "Law is moving on your door" },
            car = { "Sirens on the road, law is close", "Patrol cars rolling in", "Cruisers inbound, get ready" },
            heli = { "A helicopter is inbound with officers", "Rotors and spotlights, law is close", "Law has a bird in the air" },
        },
        other = {
            foot = { "Armed locals are closing in", "A mob with guns is on the way", "People with guns, coming your way" },
            car = { "Pickups are rolling toward you", "Armed locals coming by car", "Engines on the road, locals armed" },
            heli = { "Survivors with a helicopter, inbound", "A chopper is coming, armed locals", "Rotors close, they came by air" },
        },
    },
    arrived = {
        raider = {
            foot = { "Raiders are here, on foot", "They are in the street now", "Raiders on your block, on foot" },
            car = { "Raiders just rolled up", "Junkers skidding to a stop", "Raiders out of their cars" },
            heli = { "They dropped in from the air", "A chopper unloaded raiders", "Raiders hit the ground from a heli" },
        },
        military = {
            foot = { "Soldiers are in position", "A unit just took the street", "Troops on foot, spreading out" },
            car = { "Troops out of the trucks", "A column stopped, soldiers spilling out", "Soldiers dismounting, spreading out" },
            heli = { "Troops dropping from the bird", "Soldiers coming down, heli overhead", "Heli overhead, troops on the ground" },
        },
        law = {
            foot = { "Officers are on the street", "Law just showed up on foot", "Badges and long guns, up the road" },
            car = { "Cruisers stopped, officers out", "Patrol cars pulled up", "Law is out of the cars, weapons up" },
            heli = { "Officers dropping from a heli", "A law chopper is hovering, men down", "Heli overhead, officers on the ground" },
        },
        other = {
            foot = { "Armed locals showed up", "A mob is in the street", "Strangers with guns, on foot" },
            car = { "Pickups pulled up, armed people out", "Armed locals out of their cars", "A convoy of locals just arrived" },
            heli = { "Survivors dropped in by chopper", "A heli unloaded armed locals", "They came in by air, guns out" },
        },
    },
    assault = {
        raider = { "They are shooting, take cover", "Raiders opened fire", "Gunfire, they are coming for the door",
            "They are pushing hard, stay low" },
        military = { "Fire teams are advancing", "Controlled bursts, they are pushing in", "They are advancing in pairs",
            "Soldiers opened fire, find cover" },
        law = { "Officers opened fire", "Shots, they are pushing the entrance", "Law is advancing under cover",
            "They are firing on your position" },
        other = { "They opened fire, get down", "Armed locals are rushing in", "Shooting, they are coming at you",
            "Shots from every side" },
    },
    breach = {
        raider = { "They are breaking in", "The door is giving, they are inside", "Somebody kicked the door in" },
        military = { "They breached, stacking up inside", "Entry made, they are flooding in", "Door blown, soldiers inside" },
        law = { "Officers breached the entrance", "Door rammed, officers inside", "They forced the door, weapons up" },
        other = { "They are smashing their way in", "Windows and doors going down", "They are inside, hurry" },
    },
    holding = {
        raider = { "They stopped, holding outside", "Raiders hanging back, watching", "Quiet, they are waiting for something" },
        military = { "They are holding the perimeter", "A unit stopped, covering all exits", "They hold position, eyes on you" },
        law = { "Officers set up a perimeter", "They hold at the cars, watching", "Law is waiting outside, weapons up" },
        other = { "They stopped, looking for a way in", "Armed locals are holding back", "They are waiting outside, nervous" },
    },
    retreat = {
        raider = { "Raiders are pulling back", "They have had enough, backing off", "The crew is running" },
        military = { "The unit is withdrawing", "They are falling back in order", "Soldiers are pulling out" },
        law = { "Officers are falling back", "Law is pulling out", "They are retreating to the cars" },
        other = { "They are backing off", "The mob is breaking up", "Armed locals are running off" },
    },
    aftermath = {
        raider = { "It is quiet, the raiders are gone", "The street is empty, they are done",
            "No more raiders, check your people" },
        military = { "The unit is gone, check your gear", "No more soldiers, it is over", "Quiet again, the unit is finished" },
        law = { "No more officers, the road is quiet", "Law is gone, check the doors", "It is over, officers gone" },
        other = { "The locals are gone, it is over", "Quiet again, check your stuff", "No more shooting, it is over" },
    },
}

RaidText.compass = {
    n = "North", ne = "Northeast", e = "East", se = "Southeast", s = "South", sw = "Southwest",
    w = "West", nw = "Northwest",
}

RaidText.distance = { close = "close by", mid = "a few streets out", far = "far out" }

RaidText.sizes = { handful = "a handful", crew = "a crew", warband = "a warband" }

RaidText.etas = {
    day = "most of a day out",
    hours = "a few hours out",
    hour = "about an hour out",
    soon = "minutes out",
    now = "any second now",
}

RaidText.unknown = "unknown crew"

function RaidText.voiceOf(bloc, outlaw)
    local mapped = RaidText.blocVoice[tostring(bloc or "")]
    if mapped ~= nil then return mapped end
    if outlaw == true then return "raider" end
    return "other"
end

function RaidText.variants(phase, voice, delivery)
    local set = RaidText.lines[phase]
    if set == nil then return nil end
    local row = set[voice] or set.other
    if row == nil then return nil end
    if RaidText.byDelivery[phase] then return row[delivery] or row.foot end
    return row
end

function RaidText.pick(list, seed, slot)
    local count = #list
    if count == 0 then return nil end
    local start = math.floor(math.abs(tonumber(seed) or 0))
    local index = start - math.floor(start / count) * count + 1
    if count > 1 and RaidText.last[slot] == index then index = index - math.floor(index / count) * count + 1 end
    RaidText.last[slot] = index
    return list[index], index
end

function RaidText.line(phase, voice, delivery, seed, plain)
    local Text = ProjectALife.Text
    if plain == true then return Text.ui(RaidText.plain[phase] or RaidText.plain.warning) end
    local list = RaidText.variants(phase, voice, delivery)
    if list == nil then return Text.ui(RaidText.plain[phase] or RaidText.plain.warning) end
    local chosen = RaidText.pick(list, seed, tostring(phase) .. "|" .. tostring(voice) .. "|" .. tostring(delivery))
    return Text.ui(chosen)
end

function RaidText.tag(phase)
    return ProjectALife.Text.ui(RaidText.tags[phase] or RaidText.tags.warning)
end

function RaidText.stripLabel(index)
    return ProjectALife.Text.ui(RaidText.strip[index] or RaidText.strip[1])
end

function RaidText.octant(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    if ax < 0.5 and ay < 0.5 then return nil end
    local south, east = dy > 0, dx > 0
    if ay * 2.414 < ax then return east and "e" or "w" end
    if ax * 2.414 < ay then return south and "s" or "n" end
    if south then return east and "se" or "sw" end
    return east and "ne" or "nw"
end

function RaidText.distanceKey(tiles)
    tiles = tonumber(tiles) or 0
    if tiles <= 55 then return "close" end
    if tiles <= 110 then return "mid" end
    return "far"
end

function RaidText.sizeKey(count)
    count = tonumber(count) or 0
    if count <= 0 then return nil end
    if count <= 4 then return "handful" end
    if count <= 9 then return "crew" end
    return "warband"
end

function RaidText.etaKey(stage, leadHours)
    if stage == "near" then return "now" end
    local hours = tonumber(leadHours)
    if hours == nil then return nil end
    if hours >= 12 then return "day" end
    if hours >= 2 then return "hours" end
    if hours >= 0.75 then return "hour" end
    return "soon"
end

function RaidText.where(dx, dy)
    local Text = ProjectALife.Text
    local key = RaidText.octant(dx, dy)
    if key == nil then return nil end
    local tiles = math.sqrt(dx * dx + dy * dy)
    return Text.ui("{dir}, {dist}", { dir = Text.ui(RaidText.compass[key]),
        dist = Text.ui(RaidText.distance[RaidText.distanceKey(tiles)]) })
end

function RaidText.size(count)
    local key = RaidText.sizeKey(count)
    if key == nil then return nil end
    return ProjectALife.Text.ui(RaidText.sizes[key])
end

function RaidText.eta(stage, leadHours)
    local key = RaidText.etaKey(stage, leadHours)
    if key == nil then return nil end
    return ProjectALife.Text.ui(RaidText.etas[key])
end

function RaidText.who(name)
    if type(name) == "string" and name ~= "" then return name end
    return ProjectALife.Text.ui(RaidText.unknown)
end

function RaidText.waveLabel(wave, waves)
    wave, waves = tonumber(wave), tonumber(waves)
    if wave == nil or waves == nil or waves < 2 then return nil end
    return ProjectALife.Text.ui("WAVE {wave}/{waves}", { wave = math.floor(wave), waves = math.floor(waves) })
end

function RaidText.parts(phase, facts)
    local list = {}
    local function add(value) if value ~= nil and value ~= "" then list[#list + 1] = value end end
    if phase == "warning" or phase == "near" then
        add(RaidText.eta(phase, facts.leadHours))
        add(RaidText.who(facts.faction))
        add(RaidText.size(facts.count))
    elseif phase == "aftermath" then
        add(RaidText.who(facts.faction))
    else
        if facts.dx ~= nil and facts.dy ~= nil then add(RaidText.where(facts.dx, facts.dy)) end
        add(RaidText.who(facts.faction))
        add(RaidText.size(facts.count))
    end
    return list
end

function RaidText.join(parts, count)
    local out = ""
    for index = 1, math.min(count or #parts, #parts) do
        out = out == "" and parts[index] or (out .. "  /  " .. parts[index])
    end
    return out
end

return RaidText
