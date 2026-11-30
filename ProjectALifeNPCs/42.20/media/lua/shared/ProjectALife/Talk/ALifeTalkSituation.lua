require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Talk/ALifeDialogueGuard"
require "ProjectALife/Talk/ALifeDialogueTrees"

ProjectALife = ProjectALife or {}

local Sit = { option = "dialogue_situation_questions", maxShown = 2, cacheMs = 1500, nightFrom = 21, nightTo = 5, hurtBelow = 85 }
ProjectALife.TalkSituation = Sit

Sit.rows = {
    { id = "F3_HURT_SELF", text = "Where can I patch myself up around here?", sit = { "me_hurt" },
        impact = "They point you to somewhere quiet to rest" },
    { id = "F3_HURT_THEM", text = "You look hurt, do you need a hand?", sit = { "they_hurt" },
        impact = "They tell you how bad it really is" },
    { id = "F3_NIGHT_SAFE", text = "Is it safe to be out after dark?", sit = { "night" },
        impact = "They tell you what moves at night" },
    { id = "F3_NIGHT_WATCH", text = "Does somebody keep watch while you rest?", sit = { "night", "squad" },
        impact = "Learn how they guard their sleep" },
    { id = "F3_RAIN_SHELTER", text = "Any dry place nearby to wait this out?", sit = { "rain" },
        impact = "They name a place to get out of the rain" },
    { id = "F3_COLD_WARM", text = "How are you keeping warm?", sit = { "cold" },
        impact = "Free advice on surviving the cold" },
    { id = "F3_HEAT", text = "How do you cope with this heat?", sit = { "hot" },
        impact = "Free advice on surviving the heat" },
    { id = "F3_ARMED", text = "What are you carrying?", sit = { "armed" },
        impact = "They size you up as they answer" },
    { id = "F3_LEADER", text = "Who's in charge of your group?", sit = { "squad" },
        impact = "Learn how the group is run" },
    { id = "F3_FOG", text = "Can you see anything out there in this fog?", sit = { "fog" },
        impact = "They tell you what they have seen" },
    { id = "F3_SNOW", text = "Seen any tracks in the snow?", sit = { "snow" },
        impact = "They tell you whose tracks they saw" },
    { id = "F3_STORM", text = "Think this storm will pass soon?", sit = { "storm" },
        impact = "They tell you what the sky is doing" },
}

Sit.lines = {
    ["F3_HURT_SELF.ok"] = {
        any = { "Somewhere with a door that locks, and clean water if you can find it", "Get off the street first, then worry about the bandage", "Find a room with one way in, patch it there, never in the open" },
        rescue = { "Sit down, let me see it, then I'll show you how to wrap it properly", "Come with me, I have clean cloth and a quiet corner", "Keep pressure on it and follow me, there's a back room" },
        law = { "Get inside, away from windows, then dress it", "Back room of any house with the curtains drawn, and do it quick", "Not in the street, find a room with one door" },
        mil = { "Break contact first, treat it second, find a room with one door", "Get out of sight and dress it, then keep moving", "Seal the wound, then find cover, in that order" },
        out = { "We don't run a clinic, try the houses on the edge of town", "Not here, find your own hole to bleed in", "Go on, bleed somewhere else, there's a farmhouse down the road" },
        raid = { "Bleed somewhere else", "Not my problem, walk it off", "Don't care, just don't do it on our ground" },
    },
    ["F3_HURT_THEM.ok"] = {
        any = { "I'll live, it looks worse than it is", "Bad enough, but I can still walk", "Don't worry about me, worry about yourself" },
        civ = { "It hurts like hell, but thank you for asking", "It's deeper than I let on, I just don't want a fuss", "A bandage wouldn't hurt, if you've got one" },
        rescue = { "I know what to do with it, it just takes time", "I've patched worse, thanks for noticing", "It's clean, it's just sore" },
        law = { "Fine, keep your eyes on the road", "It's a scratch, don't make it a thing", "I've been hit before, I'll manage" },
        mil = { "Wound is not critical, I'll manage", "Functional, thank you", "I can carry on, it's not slowing me" },
        out = { "Mind your own business, it's a scratch", "Looks worse than it is, back off", "I don't need help, I need a drink" },
        raid = { "Back off", "I didn't ask", "Touch me and you'll need help too" },
    },
    ["F3_NIGHT_SAFE.ok"] = {
        any = { "Not really, the dead don't sleep and neither do the crews", "I stay in after dark, it's the sounds that get you", "If you have to move, keep it quiet and keep your light low" },
        civ = { "I won't go out after sundown, not for anything", "Nights are when they find you, so we lock up early", "Lights draw them, so we sit in the dark" },
        law = { "After dark the roads belong to whoever shoots first, stay in", "Curfew's not official but it's smart, stay off the roads", "Night patrol sees more trouble than the day does" },
        mil = { "Night movement is high risk, avoid it", "Low light favors the unprepared, stay put", "Observation is poor at night, we hold position" },
        out = { "Night's when the good stuff moves, if you can stand it", "Safe is relative, we like the dark, they like it more", "Don't bring a light unless you want company" },
        raid = { "Dark is when we hunt, so no", "Safe? For who?", "You're out at night, you're asking for it" },
    },
    ["F3_NIGHT_WATCH.ok"] = {
        any = { "We take turns, two hours each", "Always, somebody's awake", "Not enough of us to do it properly, but we try" },
        law = { "Rotating watch, two on, two off", "Someone's on the door all night, no exceptions", "We keep it tight, shifts on the hour" },
        mil = { "Standing watch rotation, posted at all approaches", "Two on post, rest of the team sleeps", "Fire watch and security, no gaps" },
        out = { "Whoever loses the coin toss, and he better stay awake", "Always, or somebody gets his throat cut", "The new guy takes it, he doesn't get a vote" },
        raid = { "Somebody always is, don't try anything", "You want to know our schedule? No", "We sleep light and shoot first" },
    },
    ["F3_RAIN_SHELTER.ok"] = {
        any = { "Try the houses on the next street, the roofs are still good", "Under the awning at the corner, or inside if you knock first", "Rain covers the noise, which helps and hurts, keep moving if you can" },
        civ = { "There's a porch two doors down, nobody's using it", "I'd offer, but we're crowded, try the garage across the road", "Get off the road, it's slick and loud" },
        law = { "Find a roof and stay put until it eases", "Visibility is bad, so is hearing, don't walk blind", "Any of the shops will do, check them first" },
        mil = { "Take cover, rain reduces visibility and sound", "Hold in a structure until it clears", "Wet gear is a liability, get under a roof" },
        out = { "Under a roof, genius", "Wait it out at the gas station, but keep your hands out", "Not here, try the garage down the road" },
        raid = { "Get wet for all I care", "Go find a tree", "We're not a hotel" },
    },
    ["F3_COLD_WARM.ok"] = {
        any = { "Layers, and a fire when it's safe", "I sleep in my coat and burn what I can", "Keep moving by day, keep close by night" },
        civ = { "Blankets, hot water, and sharing a room with everyone", "We burn the furniture, one chair at a time", "Hats and scarves, and a candle in a tin can" },
        rescue = { "Keep your core warm, feet dry, and don't let anyone sleep outside", "Hot drinks and dry socks do more than a fire", "Cold kills slowly, don't ignore the shaking" },
        law = { "Patrol keeps us moving, so we stay warm", "Layers, and a fire only at the back of the building", "Thermos in the car, as long as there's gas" },
        mil = { "Layering and discipline, nothing more", "Cold weather kit, and we rotate in from the post", "Heat discipline, fire only when hidden" },
        out = { "Anything that burns, the neighbors included", "Stole a woodstove, it's the best thing I ever took", "You get a coat first, then you get everything else" },
        raid = { "We take coats", "We take a fire and sit by it", "You want warm? Get a coat from somebody who died" },
    },
    ["F3_HEAT.ok"] = {
        any = { "Shade and water, move before noon and after dusk", "Loose clothes and slow work, it's the sweat that gets you", "Find a cellar, it stays cool all day" },
        civ = { "We hang wet sheets in the windows, it helps a little", "I sit in the shade and don't move, that's the whole trick", "Water first, everything else after" },
        rescue = { "Drink before you're thirsty, rest in shade, watch for dizziness", "Heat takes people quietly, keep an eye on each other", "Cool the neck and wrists, it helps more than you'd think" },
        law = { "Work early, rest at noon, drink often", "Keep the cruiser in the shade, if it runs", "Hydrate, stay in the shade, don't run" },
        mil = { "Hydrate, rotate, limit exertion", "Heat casualties are preventable, discipline matters", "Move in the morning, rest in the afternoon" },
        out = { "Drink, shut up, and keep out of the sun", "Shirt off and complain, that's the plan", "Find a pool, any pool, even a dirty one" },
        raid = { "Take their water", "Complain less, drink more", "Don't care, keep moving" },
    },
    ["F3_ARMED.ok"] = {
        any = { "Enough to keep us alive, no more", "That's my business, friend", "More than I wanted and less than I need" },
        civ = { "Just a little something for the bad nights", "Nothing fancy, and I hope I never use it", "Enough to scare someone off, hopefully" },
        law = { "Standard issue and a few extras, keep your hands visible", "Lawful carry, lawful use, nothing you need to worry about", "Enough to do the job, and you'd best not test it" },
        mil = { "Authorized equipment, nothing further", "That is not information I share", "Sufficient for the task" },
        out = { "A friend you don't want to meet in the dark", "Plenty, and I know how to use it", "Wouldn't you like to know" },
        raid = { "Enough to put you down", "Ask me again and you'll find out", "Plenty, and we want yours too" },
    },
    ["F3_LEADER.ok"] = {
        any = { "We don't have a boss, we sort it out when it matters", "Someone has to be, and it's whoever's least tired", "We talk it through, mostly" },
        civ = { "Nobody wanted it, so we take turns", "There's a woman who keeps us together, I won't say her name", "Whoever has the plan today" },
        law = { "Sergeant's around, I'm not the one to ask", "Chain of command still holds, just smaller", "We follow the one who did it before, and the one before him is gone" },
        mil = { "Chain of command is not your concern", "Command is intact, that's all I'll say", "You'll speak to the officer if he allows it" },
        out = { "I'm in charge of me, the boss handles the rest", "He's the one with the biggest gun, that's all you need", "There's a guy, you don't talk to him, he talks to you" },
        raid = { "The boss, and you don't want to meet him", "Mine, and he says no", "Keep walking and you'll never have to know" },
    },
    ["F3_FOG.ok"] = {
        any = { "Not past the next house, it swallows everything", "Shapes, mostly, can't tell what's alive", "I don't trust anything I can't see, stay close" },
        civ = { "Sounds carry funny in it, I don't like it", "I thought I saw someone, then I didn't", "The dead use it too, so keep your voice down" },
        law = { "Visibility's zero, so are my patrols", "Sit tight, don't engage what you can't see", "If you hear a footstep, assume it's not friendly" },
        mil = { "Visibility under fifty meters, hold position", "Fog limits observation, we are static", "No patrol until it lifts" },
        out = { "It's good cover, watch who's using it", "Perfect weather to rob someone", "Foggy mornings are when we like to work" },
        raid = { "Good, they can't see us coming", "Fog's our friend", "Walk into it and see" },
    },
    ["F3_SNOW.ok"] = {
        any = { "Boots, a few days old, heading north", "Deer, mostly, and one set that wasn't", "A trail I didn't like, so I went the other way" },
        civ = { "Child's footprints near the fence, I hope they got inside", "A dragging line, like someone was pulling something heavy", "Too many to count, and some barefoot" },
        law = { "Fresh prints by the road, two people, one limping", "A trail leading to the old gas station, we're watching it", "Vehicle tracks, recent, not ours" },
        mil = { "Tracks confirmed, small unit, moving east", "Footprints at the perimeter, investigated", "Vehicle and foot sign near the road, reported" },
        out = { "Yeah, a bunch, none I'll tell you about", "Somebody's been creeping, we'll find him", "Snow shows everything, that's why we don't go out" },
        raid = { "Maybe, why do you care", "We saw you coming a mile off", "Footprints are for finding people, so yes" },
    },
    ["F3_STORM.ok"] = {
        any = { "Hours yet, by the look of it", "It'll blow itself out by morning, if we're lucky", "Long enough to ruin a day, short enough to survive" },
        civ = { "Last storm took half our roof, I'm not sleeping under this one", "Thunder makes everyone jumpy, give it time", "Wind like this means trees down, stay off the roads" },
        law = { "The weather service is long gone, my knee says tonight", "Roads will be worse after, so don't travel", "Power's out and so is half the town's patience" },
        mil = { "Forecast unavailable, assume severe for several hours", "Hold position until it clears", "Storm limits air and ground movement" },
        out = { "Storms are good for business, nobody's watching", "Long enough to loot a street", "It'll pass, or it won't, who cares" },
        raid = { "Good, nobody sees us", "It's not going anywhere, neither are you", "Shut up and watch the door" },
    },
}

function Sit.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(Sit.option) == true
end

function Sit.install()
    local data, lines = ProjectALife.FactionTalkData, ProjectALife.FactionTalkLines
    if data.sitInstalled == true then return 0 end
    data.sitInstalled = true
    local added = 0
    for _, row in ipairs(Sit.rows) do
        data.rows[#data.rows + 1] = { id = row.id, tab = "Personal", text = row.text, impact = row.impact, effect = "flavor",
            sit = row.sit, flag = Sit.option, stances = { friendly = true, neutral = true, careful = true } }
        added = added + 1
    end
    for key, set in pairs(Sit.lines) do lines.sets[key] = set end
    return added
end

function Sit.hour()
    if type(getGameTime) ~= "function" then return nil end
    local time = getGameTime()
    if time == nil or type(time.getHour) ~= "function" then return nil end
    return tonumber(time:getHour())
end

function Sit.addWeather(tags)
    local facts = ProjectALife.WorldFacts
    if facts == nil or type(facts.weatherTags) ~= "function" then return end
    facts.weatherTags(tags, facts.nowMs())
end

function Sit.playerHurt(player)
    if player == nil or type(player.getBodyDamage) ~= "function" then return false end
    local damage = player:getBodyDamage()
    if damage == nil or type(damage.getOverallBodyHealth) ~= "function" then return false end
    return (tonumber(damage:getOverallBodyHealth()) or 100) < Sit.hurtBelow
end

function Sit.tags(view)
    if type(view) ~= "table" then return {} end
    local now = ProjectALife.DialogueGuard.nowMs()
    local cache = Sit.cache
    if cache ~= nil and cache.uid == view.uid and cache.record == view.record and now - cache.at < Sit.cacheMs then return cache.tags end
    local tags = Sit.build(view)
    Sit.cache = { uid = view.uid, record = view.record, at = now, tags = tags }
    return tags
end

function Sit.build(view)
    local tags = {}
    local hour = Sit.hour()
    if hour ~= nil and (hour >= Sit.nightFrom or hour < Sit.nightTo) then tags.night = true end
    Sit.addWeather(tags)
    if tags.winter == true then tags.cold = true end
    if tags.storm == true then tags.rain = true end
    if Sit.playerHurt(view.player) then tags.me_hurt = true end
    local record = view.record
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory ~= nil and memory.groupId ~= nil then tags.squad = true end
    local speech = ProjectALife.Speech
    local shell = speech ~= nil and view.uid ~= nil and type(speech.findShell) == "function" and speech.findShell(view.uid) or nil
    if shell ~= nil then
        local guard = ProjectALife.DialogueGuard
        local data = guard.dataOf(shell)
        if guard.hurt(data) then tags.they_hurt = true end
        if guard.weapon(shell) ~= "none" then tags.armed = true end
    end
    return tags
end

function Sit.lead(pool, available, asked, heads, limit)
    local room = math.min(Sit.maxShown, limit - heads - 1)
    if room <= 0 then return pool end
    local picked, taken = {}, {}
    for _, row in ipairs(Sit.rows) do
        if #picked < room and available[row.id] ~= nil and asked[row.id] ~= true then
            picked[#picked + 1] = row.id
            taken[row.id] = true
        end
    end
    if #picked == 0 then return pool end
    local out = { pool[1] }
    for _, id in ipairs(picked) do out[#out + 1] = id end
    for index = 2, #pool do
        if not taken[pool[index]] then out[#out + 1] = pool[index] end
    end
    return out
end

function Sit.matches(row, view)
    if type(row) ~= "table" or type(row.sit) ~= "table" then return true end
    if not Sit.on() then return false end
    local tags = Sit.tags(view)
    for _, need in ipairs(row.sit) do
        if tags[need] ~= true then return false end
    end
    return true
end

Sit.install()

return Sit
