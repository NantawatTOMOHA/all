--[[
    Stay With Me: Sim Life - a daily routine at home.
    Instead of picking jobs at random all day, they follow the clock:
      06-08 wake up: teeth, shower, a smoke        08-10 breakfast, then the dishes
      10-12 cleaning time (laundry on Mon and Thu)  12-14 lunch
      14-17 free time: hobbies, the car (daytime only), the sofa, a smoke
      17-19 dinner, then the dishes                 19-22 TV / sofa evening
      22-24 wind down, bed                          00-06 asleep
    Needs still come first (the loo, a wash when they stink, a fire when it's cold).
    When a new part of the day starts, they say so now and then ("Right, cleaning time.").
]]
require "StayWithMeChill"

local C = SWMChill
local function say(t) if C.say then C.say(t) end end
local function pick(t) return t[1 + ZombRand(#t)] end

local BLOCKS = {
    { from = 0,  to = 6,  name = "night",   w = { sleep = 220, loo = 0, rest = 5 } },
    { from = 6,  to = 8,  name = "morning", w = { teeth = 45, shower = 35, smoke = 8, snack = 12, couch = 10, rest = 4, gym = 12 } },
    { from = 8,  to = 10, name = "breakfast", w = { cook = 55, snack = 10, dishes = 25, smoke = 5, couch = 10 } },
    { from = 10, to = 12, name = "chores",  w = { tidy = 45, laundry = 20, dishes = 15, smoke = 3, potter = 6, mechanic = 12, gear = 12, sew = 10 } },
    { from = 12, to = 14, name = "lunch",   w = { cook = 45, snack = 15, dishes = 18, couch = 15, smoke = 4 } },
    { from = 14, to = 17, name = "free",    w = { fun = 25, couch = 22, potter = 15, mechanic = 20, smoke = 5, rest = 10, fire = 0, gym = 18, gear = 10, sew = 15 } },
    { from = 17, to = 19, name = "dinner",  w = { cook = 55, dishes = 22, smoke = 4, couch = 12 } },
    { from = 19, to = 22, name = "evening", w = { couch = 70, fun = 12, smoke = 5, snack = 8, teeth = 3, mechanic = 5, sew = 8 } },
    { from = 22, to = 24, name = "bedtime", w = { teeth = 30, sleep = 60, couch = 15, shower = 8, smoke = 3 } },
}
local SAYS = {
    morning = { "Morning. Teeth, shower, coffee. In that order.", "Right, up and at 'em." },
    breakfast = { "Breakfast time. I'm starving.", "Who wants breakfast?" },
    chores = { "Right, cleaning time.", "Okay. Chores. Ugh.", "This place won't clean itself." },
    lunch = { "Lunch!", "Is it lunchtime? It's lunchtime." },
    free = { "Free time. Finally.", "Right, what shall I do with myself..." },
    dinner = { "Dinner time. I'll cook.", "Getting hungry. Dinner?" },
    evening = { "Sofa time.", "Feet up. Long day." },
    bedtime = { "I'm getting sleepy...", "Nearly bedtime." },
}

local function blockAt(h)
    for _, b in ipairs(BLOCKS) do if h >= b.from and h < b.to then return b end end
    return BLOCKS[1]
end
C.routineBlock = blockAt

local base = C.rawWeights
C.rawWeights = function(h, night, meal)
    local orig = base(h, night, meal)
    -- what's possible right now comes from the old list (a car at base, cold out, needs)
    local can, needs = {}, {}
    for _, w in ipairs(orig) do
        local n, v = w[1], w[2]
        if n == "fire" or n == "mechanic" then can[n] = v > 0 end
        if (n == "loo" or n == "shower") and v >= 100 then needs[#needs + 1] = { n, v } end
    end
    local b = blockAt(h)
    local day = 1 pcall(function() day = getGameTime():getDay() end)   -- 0..
    local out = {}
    for n, v in pairs(b.w) do
        if (n == "mechanic" or n == "fire") and not can[n] then v = 0 end
        if n == "laundry" and (day % 7 == 0 or day % 7 == 3) then v = v * 2 end   -- washing day
        out[#out + 1] = { n, v }
    end
    if can.fire then out[#out + 1] = { "fire", 40 } end
    -- a little of everything else so it never feels robotic
    for _, n in ipairs({ "potter", "rest", "loo" }) do   -- (no aimless wandering: jobs or sitting)
        -- the loo only when they actually need to go (not every few minutes for nothing)
        local needLoo = C.needs and (C.needs.bladder or 0) >= 40
        if not b.w[n] and (n ~= "loo" or needLoo) then out[#out + 1] = { n, n == "loo" and 2 or 3 } end
    end
    for _, e in ipairs(needs) do out[#out + 1] = e end
    -- a new part of the day: they say so now and then
    if C.routineName ~= b.name then
        C.routineName = b.name
        if C.on and SAYS[b.name] and ZombRand(3) == 0 then say(pick(SAYS[b.name])) end
    end
    return out
end

print("[SWMRoutine] ready: daily routine at home")
