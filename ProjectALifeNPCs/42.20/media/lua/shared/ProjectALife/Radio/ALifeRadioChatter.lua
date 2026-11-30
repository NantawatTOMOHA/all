require "ProjectALife/Radio/ALifeRadio3"

ProjectALife = ProjectALife or {}

if ProjectALife.RadioChatter ~= nil then return ProjectALife.RadioChatter end

local Chatter = { rows = {}, byId = {}, order = {} }
ProjectALife.RadioChatter = Chatter

function Chatter.add(row)
    if type(row) ~= "table" or type(row.id) ~= "string" or Chatter.byId[row.id] ~= nil then return false end
    Chatter.byId[row.id] = row
    Chatter.order[#Chatter.order + 1] = row.id
    Chatter.rows[#Chatter.rows + 1] = row
    return true
end

function Chatter.hourFits(window, hour)
    if window == nil then return true end
    local from, to = window[1], window[2]
    if from <= to then return hour >= from and hour < to end
    return hour >= from or hour < to
end

function Chatter.fits(row, ctx)
    if (row.minDay or 0) > (ctx.day or 0) then return false end
    if not Chatter.hourFits(row.hours, ctx.hour or 12) then return false end
    if row.weather ~= nil then
        local ok = false
        for _, name in ipairs(row.weather) do
            if name == ctx.weather then ok = true end
        end
        if not ok then return false end
    elseif ctx.weather == "storm" and row.calm == true then
        return false
    end
    return true
end

function Chatter.pick(ctx, rand, recent)
    local skip = {}
    for _, id in ipairs(recent or {}) do skip[id] = true end
    local pool = {}
    for _, row in ipairs(Chatter.rows) do
        if not skip[row.id] and Chatter.fits(row, ctx) then pool[#pool + 1] = row end
    end
    if #pool == 0 then return nil end
    local index = math.floor((tonumber(rand) or 0) * #pool) + 1
    if index > #pool then index = #pool end
    return pool[index]
end

local NIGHT = { 21, 5 }
local MORNING = { 5, 11 }
local DAY = { 9, 18 }
local EVENING = { 17, 22 }

Chatter.add({ id = "bridge_clear", hours = DAY, lines = {
    { name = "Patrol Three", text = "Bridge is clear, heading back", color = 1 },
    { name = "Gate", text = "Copy, kettle is on", color = 1 } } })
Chatter.add({ id = "hardware_store", hours = DAY, lines = {
    { name = "Patrol Two", text = "Two of them at the hardware store, leaving them be", color = 1 },
    { name = "Gate", text = "Good call, stay off the glass", color = 1 } } })
Chatter.add({ id = "dogs_north", calm = true, lines = {
    { name = "Patrol Three", text = "Dogs barking on the north road again", color = 1 },
    { name = "Gate", text = "Dogs or something under them", color = 1 },
    { name = "Patrol Three", text = "Not stopping to find out", color = 1 } } })
Chatter.add({ id = "dark_boot", hours = NIGHT, lines = {
    { name = "Patrol One", text = "Dark as the inside of a boot out here", color = 1 },
    { name = "Gate", text = "Hold at the culvert till first light", color = 1 } } })
Chatter.add({ id = "water_tower", lines = {
    { name = "Gate", text = "Anybody near the water tower", color = 1 },
    { name = "Patrol Two", text = "Two minutes out, nothing moving", color = 1 } } })
Chatter.add({ id = "stalled_sedan", hours = DAY, lines = {
    { name = "Patrol Two", text = "Stalled sedan on the county road, doors open, nobody in it", color = 1 },
    { name = "Gate", text = "Mark it and keep walking", color = 1 } } })
Chatter.add({ id = "morning_check", hours = MORNING, lines = {
    { name = "Gate", text = "Morning check, everybody sound off", color = 1 },
    { name = "Patrol One", text = "One", color = 1 },
    { name = "Patrol Two", text = "Two", color = 1 },
    { name = "Patrol Three", text = "Three, and cold", color = 1 } } })
Chatter.add({ id = "light_going", hours = EVENING, lines = {
    { name = "Gate", text = "Light is going, be inside before dark", color = 1 },
    { name = "Patrol Three", text = "Almost there, my feet hate me", color = 1 } } })
Chatter.add({ id = "radio_check", lines = {
    { name = "Patrol One", text = "Radio check", color = 1 },
    { name = "Gate", text = "Loud and clear", color = 1 },
    { name = "Patrol One", text = "Loud and cold", color = 1 } } })
Chatter.add({ id = "short_please", lines = {
    { name = "Gate", text = "Keep it short folks, batteries do not grow on trees", color = 1 } } })
Chatter.add({ id = "soup_six", hours = EVENING, lines = {
    { name = "Gate", text = "Soup at six, bring your own spoon", color = 1 } } })
Chatter.add({ id = "lost_goat", hours = DAY, lines = {
    { name = "Gate", text = "We lost a goat, if you see a goat it is ours", color = 1 },
    { name = "Stranger", text = "I have seen several goats, which one", color = 3 },
    { name = "Gate", text = "The angry one", color = 1 } } })
Chatter.add({ id = "generator", lines = {
    { name = "Gate", text = "Generator is down, if you hear banging that is us fixing it", color = 1 } } })
Chatter.add({ id = "quiet_worry", lines = {
    { name = "Gate", text = "All quiet on the north side", color = 1 },
    { name = "Patrol Two", text = "Quiet is when I start to worry", color = 1 } } })
Chatter.add({ id = "east_smoke", hours = DAY, lines = {
    { name = "Patrol One", text = "Smoke over the east ridge, not ours", color = 1 },
    { name = "Gate", text = "Mark it, stay off that side", color = 1 } } })
Chatter.add({ id = "kid_bike", hours = DAY, lines = {
    { name = "Patrol Three", text = "Found a kid's bike in the road, left it where it lay", color = 1 } } })
Chatter.add({ id = "bare_feet", weather = { "snow" }, lines = {
    { name = "Patrol Two", text = "Tracks in the snow, bare feet, I did not follow them", color = 1 } } })
Chatter.add({ id = "south_ramp", weather = { "snow" }, lines = {
    { name = "Gate", text = "Snow is piling up on the south ramp, shovels needed", color = 1 },
    { name = "Patrol One", text = "Tell them to bring the good shovel this time", color = 1 } } })

Chatter.add({ id = "mae_knife", hours = DAY, lines = {
    { name = "Trader Mae", text = "Cans, batteries, one good knife, trading till noon", color = 2 },
    { name = "Stranger", text = "What do you want for the knife", color = 3 },
    { name = "Trader Mae", text = "Dry socks, I am serious", color = 2 } } })
Chatter.add({ id = "mae_salt", hours = MORNING, lines = {
    { name = "Trader Mae", text = "Anyone want salt, I have far too much salt", color = 2 } } })
Chatter.add({ id = "dob_gas", hours = DAY, lines = {
    { name = "Trader Dob", text = "Gas for sale, fair price, no haggling before breakfast", color = 2 } } })
Chatter.add({ id = "mae_thermos", hours = DAY, lines = {
    { name = "Trader Mae", text = "Lost my good thermos, find it and I owe you a can", color = 2 } } })
Chatter.add({ id = "dob_bandages", hours = DAY, lines = {
    { name = "Trader Dob", text = "Got bandages by the crate, do not ask where from", color = 2 } } })
Chatter.add({ id = "mae_mud", weather = { "rain" }, lines = {
    { name = "Trader Mae", text = "Roads are soup, nobody is moving trucks today", color = 2 } } })
Chatter.add({ id = "mae_boots", hours = DAY, lines = {
    { name = "Patrol Two", text = "Traded my spare boots for a cat, best deal this month", color = 1 },
    { name = "Trader Mae", text = "I want my boots back, the cat is a fraud", color = 2 } } })
Chatter.add({ id = "mae_coffee", hours = MORNING, lines = {
    { name = "Trader Mae", text = "Coffee substitute, roasted acorns, do not ask", color = 2 } } })

Chatter.add({ id = "anyone_there", lines = {
    { name = "Stranger", text = "Anyone on this band", color = 3 },
    { name = "Stranger", text = "Anyone at all", color = 3 },
    { name = "Stranger", text = "Guess not", color = 3 } } })
Chatter.add({ id = "red_roof", hours = DAY, lines = {
    { name = "Stranger", text = "If you hear this I am on the red roof west of the diner, no hurry", color = 3 } } })
Chatter.add({ id = "lost_days", lines = {
    { name = "Stranger", text = "Lost track of the days again", color = 3 } } })
Chatter.add({ id = "church_bell", hours = MORNING, lines = {
    { name = "Stranger", text = "Is that a church bell still going", color = 3 },
    { name = "Stranger", text = "No wait, that is my kettle, sorry", color = 3 } } })
Chatter.add({ id = "engine_heard", lines = {
    { name = "Stranger", text = "Anybody hear that engine just now", color = 3 },
    { name = "Patrol Two", text = "Heard it, west side, going away from us", color = 1 } } })
Chatter.add({ id = "lake_water", hours = DAY, lines = {
    { name = "Stranger", text = "Anyone know if the lake water is any good", color = 3 },
    { name = "Patrol Three", text = "Boil it, always boil it", color = 1 } } })
Chatter.add({ id = "mattress", hours = MORNING, lines = {
    { name = "Stranger", text = "Moving north tomorrow, anybody want a spare mattress", color = 3 },
    { name = "Trader Mae", text = "Why would you carry a mattress", color = 2 } } })
Chatter.add({ id = "test_test", lines = {
    { name = "Stranger", text = "Test test, is this thing on", color = 3 },
    { name = "Gate", text = "Yes, and stop shouting", color = 1 } } })
Chatter.add({ id = "porch_light", hours = NIGHT, lines = {
    { name = "Stranger", text = "Whoever left the porch light on, thank you", color = 3 },
    { name = "Stranger", text = "It helped more than you know", color = 3 } } })
Chatter.add({ id = "humming", hours = NIGHT, lines = {
    { name = "Stranger", text = "Who keeps humming on this channel", color = 3 } } })

Chatter.add({ id = "cant_sleep", hours = NIGHT, lines = {
    { name = "Late Operator", text = "Cannot sleep, anybody up", color = 3 },
    { name = "Late Operator", text = "Fine, I will talk to the static", color = 3 } } })
Chatter.add({ id = "same_song", hours = NIGHT, lines = {
    { name = "Late Operator", text = "Third night with the same song stuck in my head", color = 3 } } })
Chatter.add({ id = "moon_yard", hours = NIGHT, weather = { "clear" }, lines = {
    { name = "Late Operator", text = "Moon is out, I can see every one of them in the yard like furniture", color = 3 } } })
Chatter.add({ id = "knee_rain", hours = NIGHT, weather = { "clear", "cloudy" }, lines = {
    { name = "Late Operator", text = "My knee says rain by morning", color = 3 } } })
Chatter.add({ id = "counting_cars", hours = NIGHT, lines = {
    { name = "Late Operator", text = "Counting cars on the highway from my window, zero so far tonight", color = 3 } } })

Chatter.add({ id = "rain_sideways", weather = { "rain" }, lines = {
    { name = "Gate", text = "Rain is coming in sideways, pull the patrols back", color = 1 },
    { name = "Patrol Two", text = "Already under the awning", color = 1 } } })
Chatter.add({ id = "lightning_ridge", weather = { "storm" }, lines = {
    { name = "Gate", text = "Lightning on the ridge, keep the sets off the roof", color = 1 },
    { name = "Patrol One", text = "Copy, taking mine inside", color = 1 } } })
Chatter.add({ id = "thunder_close", weather = { "storm" }, lines = {
    { name = "Stranger", text = "Thunder is right on top of me, going off the air", color = 3 } } })
Chatter.add({ id = "fog_hood", weather = { "fog" }, lines = {
    { name = "Patrol Three", text = "Cannot see past the hood, creeping", color = 1 },
    { name = "Gate", text = "Walk it, do not drive it", color = 1 } } })
Chatter.add({ id = "fog_mailbox", weather = { "fog" }, lines = {
    { name = "Stranger", text = "Fog so thick I walked into a mailbox", color = 3 } } })

Chatter.add({ id = "static_a", lines = {
    { name = "", text = "krrk ... shhhhh ... kk", color = 3 } } })
Chatter.add({ id = "static_b", lines = {
    { name = "", text = "zzt ... copy that ... zzt ... say again", color = 3 } } })
Chatter.add({ id = "static_c", hours = NIGHT, lines = {
    { name = "", text = "shhhh ... a voice, very far, counting ... shhhh", color = 3 } } })

return Chatter
