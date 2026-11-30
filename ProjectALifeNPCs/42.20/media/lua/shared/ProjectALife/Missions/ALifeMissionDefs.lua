require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Defs = {}
ProjectALife.MissionDefs = Defs

Defs.scenes = {
    dell = { faction = "alife_tolliver_freight", profile = "ui2_tolliver_01", start = "intro" },
    wade = { faction = "alife_six_mile_boys", profile = "ui2_sixmile_01", start = "standoff" },
}

Defs.recap = {
    dell = { offer = "dell_recap_offer", declined = "dell_recap_declined", active = "dell_recap_active",
        lost = "dell_recap_lost" },
}

Defs.places = {
    { place = "warehouse", rooms = { warehouse = true, loggingwarehouse = true, storageunit = true } },
    { place = "factory", rooms = { factory = true, factorystorage = true, loggingfactory = true } },
    { place = "store", rooms = { grocerystorage = true, departmentstorage = true, farmstorage = true } },
}

Defs.rows = {
    { id = "UI2_DELL_WHAT", scene = "dell", nodes = { intro = true }, text = "You look like you lost something",
        tip = "Ask what happened to him" },
    { id = "UI2_DELL_WHY", scene = "dell", nodes = { offer = true }, text = "Why not go back for it yourself?",
        tip = "Ask why he won't go himself" },
    { id = "UI2_DELL_PAY", scene = "dell", nodes = { offer = true }, text = "What's in it for me?",
        chips = { { label = "Reward", kind = "rep" } }, tip = "Ask what he can pay" },
    { id = "UI2_DELL_ACCEPT", scene = "dell", nodes = { offer = true }, text = "Alright. I'll get your bags back",
        chips = { { label = "Task", kind = "task" } }, tip = "Starts the task Left Behind" },
    { id = "UI2_DELL_NO", scene = "dell", nodes = { offer = true }, text = "Not my problem",
        chips = { { label = "Leave", kind = "leave" } }, tip = "Turn him down. You can change your mind later" },
    { id = "UI2_DELL_BACK", scene = "dell", nodes = { declined = true }, text = "About those bags of yours...",
        tip = "Ask about the job again" },
    { id = "UI2_DELL_WHERE", scene = "dell", nodes = { active = true }, text = "Where was that place again?",
        tip = "He points you to it" },
    { id = "UI2_DELL_GIVE", scene = "dell", nodes = { active = true }, needBag = true, text = "Here. Your bag",
        chips = { { label = "Hand over", kind = "task" } }, tip = "Give Dell his bag and finish the task" },
    { id = "UI2_DELL_LOST", scene = "dell", nodes = { lost = true }, text = "Six Mile took it. I'm sorry",
        tip = "Tell him what happened" },
    { id = "UI2_DELL_QUIT", scene = "dell", nodes = { active = true }, noBag = true, hold = true, text = "I'm out. Find someone else",
        chips = { { label = "Abandon", kind = "order" } }, tip = "Gives the task up" },
    { id = "UI2_DELL_AFTER", scene = "dell", nodes = { done = true }, text = "How are you holding up, Dell?",
        tip = "Just talk" },
    { id = "UI2_WADE_GIVE", scene = "wade", nodes = { standoff = true }, needBag = true, text = "Alright. Take it. I'm walking",
        chips = { { label = "Comply", kind = "calm" } }, tip = "Hand the bag over and walk away alive" },
    { id = "UI2_WADE_BLUFF", scene = "wade", nodes = { standoff = true }, hold = true, bluff = true,
        text = "Dell's whole crew is on the roof, Wade", tip = "Bluff. Better odds with a gun, armour and a good name" },
    { id = "UI2_WADE_SPLIT", scene = "wade", nodes = { standoff = true }, needBag = true, text = "There's enough in here for both of us",
        chips = { { label = "Trade", kind = "trade" } }, tip = "Give them half of what is in the bag" },
    { id = "UI2_WADE_WHO", scene = "wade", nodes = { standoff = true }, text = "How'd you even know I'd be here?",
        tip = "Ask him" },
    { id = "UI2_WADE_REFUSE", scene = "wade", nodes = { standoff = true }, hold = true, text = "Not a chance, Wade",
        chips = { { label = "Fight", kind = "order" } }, tip = "Refuse. They will open fire" },
}

Defs.lines = {
    dell_what = {
        "Lost? Yeah. Two of my people and every bag we had.. We were loading at a warehouse when the horde came down the street. Dropped everything and ran",
        "Lost is one word for it.. We had the truck half packed at a warehouse when the dead poured in. Left it all. Left Earl too",
    },
    dell_what_aimed = { "Get that barrel off me and maybe we talk", "I don't talk business down a gun. Lower it" },
    dell_what_bleeding = { "You're bleeding on my boots, friend.. Sit down a second. We dropped our bags at a warehouse when the horde came through" },
    dell_what_badge = { "A badge. Huh. Thought you folks all ran for Louisville.. Fine. We lost our bags at a warehouse when the horde came through" },
    dell_why = { "Because I watched Earl go under three of them right there in the loading bay.. I'm not walking back in there. I can't" },
    dell_pay = { "Shells. Bandages. Food I've been sitting on. And I'll owe you, which out here still means something" },
    dell_pay_good = { "Folks say you're straight. So you get the good stuff.. shells, bandages, a walkie, and food I've been hoarding" },
    dell_pay_bad = { "I heard about you.. I'll pay when the bag's in my hands, not a second before" },
    dell_accept = { "It's a {place}, about {dist} meters {dir} of here. Brown duffel, Earl's name on the strap. Watch the loading bay" },
    dell_accept_armed = { "Good, keep that out, you'll need it.. {place}, about {dist} meters {dir}. Brown duffel. Earl's name on the strap" },
    dell_accept_hurt = { "Patch yourself up first, I mean it.. {place}, about {dist} meters {dir}. Brown duffel, Earl's name on the strap" },
    dell_accept_none = { "I'd point you there but I can't even tell where we are anymore.. Ask me again somewhere else" },
    dell_no = { "Figured. Nobody walks into a warehouse for a stranger anymore", "Yeah.. can't blame you" },
    dell_back = { "Changed your mind? The bag's still out there. So are the dead" },
    dell_where = { "{place}. About {dist} meters {dir}. You'll smell it before you see it" },
    dell_quit = { "Then I'll go myself. God help me" },
    dell_give_fought = { "You went through Wade's boys? Over my bags? You're either brave or you don't care anymore.. either way, thank you" },
    dell_give_talked = { "You talked Wade Pruitt out of something? Eleven years I've known that man and never once.. thank you" },
    dell_give_ran = { "You ran with it. Smart.. Wade holds a grudge though. Watch the roads for a while" },
    dell_give_split = { "Half's gone.. still more than I had this morning. Thank you" },
    dell_give_clean = { "That's it. That's Earl's bag.. I don't know what to say. Here, take this. You earned it" },
    dell_lost = { "Wade's crew took it? ..You came back breathing. That's worth more than what was in that bag. Mostly" },
    dell_after = { "Getting by. Some days I still hear that loading bay", "Keep your head down out there. Wade won't forget your face" },
    dell_busy = { "Not now. Something's wrong out there" },
    dell_recap_offer = { "So.. those bags. You thinking about it or what" },
    dell_recap_declined = { "You again. Still not your problem, huh" },
    dell_recap_active = { "You're back. Tell me you found the place" },
    dell_recap_lost = { "You look like hell.. what happened out there" },
    wade_give = { "Smart. Slow now.. hands where I can see 'em and out the front. Don't look back" },
    wade_bluff_ok = { "..Roof's empty and we both know it. But I ain't paid enough to find out. Go on. Git" },
    wade_bluff_fail = { "Nice try. Boys" },
    wade_split = { "Now you're talking. Half the cans, half the shells.. pleasure doing business" },
    wade_who = { "We watch the warehouses, friend. Let you folks do the clearing, then we collect. Nothing personal" },
    wade_refuse = { "Then it's your funeral" },
    wade_open = { "Whoa. Whoa, easy. That bag ain't yours" },
    wade_demand = { "Set it down. Hands where I can see 'em. Walk out the front and nobody bleeds" },
    wade_warn = { "Don't you even think about raising that" },
    wade_nag = { "Still waiting on you", "Bag down. Hands up. Last time I ask nice", "You hear me in there?", "Clock's running, friend" },
}

Defs.missions = {
    left_behind = {
        id = "left_behind",
        title = "Left Behind",
        giver = "dell",
        summary = "Dell Tolliver's crew dropped their bags in a {place} when a horde came through. He wants Earl's bag back.",
        stages = {
            { id = "reach", text = "Get to the {place}", detail = "Dell said it's about {dist} meters {dir}" },
            { id = "clear", text = "Clear the {place}", detail = "Kill the dead inside" },
            { id = "bag", text = "Find Earl's bag", detail = "A brown duffel with a name on the strap" },
            { id = "ambush", text = "Get out alive", detail = "Comply, talk, fight or run" },
            { id = "return", text = "Bring the bag to Dell", detail = "Talk to Dell and hand it over" },
        },
        zombies = 7,
        spawnZombiesAt = 55,
        reachRadius = 14,
        clearRadius = 18,
        bagItem = "Base.Bag_DuffelBag",
        bagContents = { "Base.TinnedBeans", "Base.TinnedBeans", "Base.CannedChili", "Base.ShotgunShells", "Base.Bandage", "Base.Photo" },
        raiders = { "ui2_sixmile_01", "ui2_sixmile_02", "ui2_sixmile_03", "ui2_sixmile_04" },
        raiderRing = 20,
        escapeRadius = 70,
        complyRadius = 32,
        rewards = {
            full = { { "Base.ShotgunShells", 2 }, { "Base.Bullets9mm", 2 }, { "Base.Bandage", 4 }, { "Base.TinnedBeans", 3 }, { "Base.WalkieTalkie2", 1 } },
            split = { { "Base.Bandage", 2 }, { "Base.TinnedBeans", 2 } },
            lost = {},
        },
    },
}

Defs.compass = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }

function Defs.direction(fromX, fromY, toX, toY)
    local dx, dy = toX - fromX, toY - fromY
    local angle = (math.atan2 or math.atan)(dy, dx)
    local index = math.floor((angle / (math.pi * 2)) * 8 + 0.5)
    while index < 0 do index = index + 8 end
    while index > 7 do index = index - 8 end
    return Defs.compass[index + 1]
end

function Defs.row(id)
    for _, row in ipairs(Defs.rows) do if row.id == id then return row end end
    return nil
end

Defs.nomap = { row = "quest_nomap_fallback", arrowRow = "journalui_arrow", round = 10 }

function Defs.mapAvailable()
    local sandbox = type(SandboxVars) == "table" and SandboxVars.Map or nil
    if type(sandbox) ~= "table" then return true end
    return sandbox.AllowWorldMap ~= false
end

function Defs.fallbackOn()
    if Defs.mapAvailable() then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Defs.nomap.row) == true
end

function Defs.cap(text)
    text = tostring(text or "")
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

function Defs.tiles(fromX, fromY, toX, toY)
    local dx, dy = toX - fromX, toY - fromY
    local step = Defs.nomap.round
    return math.max(step, math.floor(math.sqrt(dx * dx + dy * dy) / step + 0.5) * step)
end

function Defs.townOf(x, y)
    local regions = ProjectALife.TownRegions
    if regions == nil or type(regions.distanceToTown) ~= "function" then return nil end
    local distance, town = regions.distanceToTown({ x = x, y = y })
    if type(town) ~= "table" or tonumber(distance) == nil then return nil end
    local label = town.label or town.name or town.id
    if label == nil or tonumber(town.minX) == nil or tonumber(town.maxX) == nil
            or tonumber(town.minY) == nil or tonumber(town.maxY) == nil then return nil end
    return tostring(label), distance <= 0, (town.minX + town.maxX) / 2, (town.minY + town.maxY) / 2
end

function Defs.whereLine(fromX, fromY, toX, toY)
    local Text = ProjectALife.Text
    local n = Defs.tiles(fromX, fromY, toX, toY)
    local town, inside, cx, cy = Defs.townOf(toX, toY)
    if town == nil then
        return Text.forPlayer("About {n} tiles {dir}", { n = n, dir = Defs.direction(fromX, fromY, toX, toY) })
    end
    if inside then return Text.forPlayer("In {town}, about {n} tiles away", { town = town, n = n }) end
    return Text.forPlayer("{dir} of {town}, about {n} tiles", { dir = Defs.cap(Defs.direction(cx, cy, toX, toY)), town = town, n = n })
end

function Defs.townPhrase(x, y)
    local Text = ProjectALife.Text
    local town, inside = Defs.townOf(x, y)
    if town == nil then return nil end
    if inside then return Text.forPlayer("in {town}", { town = town }) end
    return Text.forPlayer("near {town}", { town = town })
end

function Defs.speechTail(x, y)
    local phrase = Defs.townPhrase(x, y)
    if phrase == nil then return nil end
    return ProjectALife.Text.forPlayer("It's {phrase}", { phrase = phrase })
end

function Defs.markWords(arguments, player)
    if type(arguments) ~= "table" or player == nil or type(player.getX) ~= "function" then return nil end
    local x, y = tonumber(arguments.x), tonumber(arguments.y)
    if x == nil or y == nil then return nil end
    local name = type(arguments.name) == "string" and string.sub(arguments.name, 1, 60) or "Camp"
    return ProjectALife.Text.forPlayer("{name}: {where}", { name = name, where = Defs.whereLine(player:getX(), player:getY(), x, y) })
end

function Defs.decorateWhere(out, player)
    if not Defs.fallbackOn() or type(out) ~= "table" or type(out.missions) ~= "table" or player == nil then return 0 end
    local px, py = player:getX(), player:getY()
    local count = 0
    for _, mission in pairs(out.missions) do
        local target = type(mission) == "table" and mission.target or nil
        if type(target) == "table" and (mission.state == "active" or mission.state == "lost")
                and tonumber(target.x) ~= nil and tonumber(target.y) ~= nil then
            local line = Defs.whereLine(px, py, target.x, target.y)
            mission.where = line
            for _, stage in ipairs(mission.stages or {}) do
                if stage.current == true then
                    local detail = tostring(stage.detail or "")
                    stage.detail = detail == "" and line or (detail .. ". " .. line)
                end
            end
            count = count + 1
        end
    end
    return count
end

return Defs
