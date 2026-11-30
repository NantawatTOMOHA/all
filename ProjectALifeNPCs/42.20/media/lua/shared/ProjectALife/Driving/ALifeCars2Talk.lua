require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Talk/ALifeFactionTalkLines"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local C2 = ProjectALife.Cars2

local CT = {}
ProjectALife.Cars2Talk = CT

CT.data = {
    cooldown = { fuel = 12, ride = 6, jump = 6, repair = 24, directions = 24, trade = 12 },
    followMs = 120000,
    jumpCharge = 0.6, jumpBelow = 0.3,
    repairGain = 15, repairCap = 60, repairBelow = 55,
    rideMs = 180000, tradeLitres = 5, directionsRep = 2, tradeRep = 1,
    siphonKeepPct = 10,
    carRange = 12, playerCarRange = 10, lowFuelPct = 25,
    items = { { "Base.Bandage", 1 }, { "Base.TinnedBeans", 1 }, { "Base.Matches", 1 }, { "Base.Chocolate", 1 } },
}

function CT.skipped(f)
    local d = CT.data
    local skip = {}
    if f.playerCar == nil then skip.ride = true end
    if f.battery == nil or f.battery >= d.jumpBelow or f.carNearPlayer ~= true then skip.jump = true end
    if f.engine == nil or f.engine >= d.repairBelow or f.carNearPlayer ~= true then skip.repair = true end
    if f.dest == nil then skip.directions = true end
    if f.canLitres < d.tradeLitres then skip.trade = true end
    return skip
end

function CT.askFacts(ctx, f)
    return { rep = ctx.opinion, fuel = f.fuel, hostile = ctx.stance == "hostile", asked = CT.skipped(f),
        hasCan = f.canLitres > 0.4, carNear = f.playerCar ~= nil }
end

function CT.visible(ctx)
    local cached = ctx.facts.carsVisible
    if cached ~= nil then return cached end
    local f = Hook.facts(ctx, "cars")
    local set = {}
    if f ~= nil and C2 ~= nil then
        for _, id in ipairs(C2.askVisible(CT.askFacts(ctx, f))) do set[id] = true end
    end
    ctx.facts.carsVisible = set
    return set
end

function CT.canHelp(f)
    return f.canLitres > 0.4 or (f.playerCar ~= nil and f.playerCarFuel > CT.data.siphonKeepPct + 5)
end

function CT.gateFor(ask)
    return function(ctx)
        local f = Hook.facts(ctx, "cars")
        if f == nil then return false, "nocar" end
        if not CT.visible(ctx)[ask] then return false, "ask" end
        if ask == "fuel" then
            if ctx.row == "T2_CAR_FUEL_GIVE" then return f.canLitres > 0.4, "can" end
            if ctx.row == "T2_CAR_FUEL_SIPHON" then return f.playerCar ~= nil and f.playerCarFuel > CT.data.siphonKeepPct + 5, "car" end
            return not CT.canHelp(f), "help"
        end
        if ask == "ride" then return f.playerCar ~= nil, "car" end
        if ask == "jump" then return f.battery ~= nil and f.battery < CT.data.jumpBelow and f.carNearPlayer == true, "battery" end
        if ask == "repair" then return f.engine ~= nil and f.engine < CT.data.repairBelow and f.carNearPlayer == true, "engine" end
        if ask == "directions" then return f.dest ~= nil, "dest" end
        if ask == "trade" then return f.canLitres >= CT.data.tradeLitres, "can" end
        return true
    end
end

CT.rows = {
    { id = "T2_CAR_FUEL_GIVE", ask = "fuel", priority = 10, text = "Here, take my can and fill up",
        impact = "They get fuel and warm to you", risk = "Uses fuel from your can" },
    { id = "T2_CAR_FUEL_SIPHON", ask = "fuel", priority = 12, text = "Siphon it out of my tank",
        impact = "They get fuel and warm to you", risk = "Drains your car" },
    { id = "T2_CAR_FUEL_REFUSE", ask = "fuel", priority = 14, text = "Can't help, I've got nothing spare",
        impact = "They hear a no", risk = "Costs standing" },
    { id = "T2_CAR_JUMP", ask = "jump", priority = 20, text = "Pop the hood, I'll jump that battery",
        impact = "Brings a dead battery back", risk = "Needs your car close" },
    { id = "T2_CAR_REPAIR", ask = "repair", priority = 22, text = "Let me look at that engine",
        impact = "Fixes some engine damage", risk = "They need to know you" },
    { id = "T2_CAR_RIDE", ask = "ride", priority = 24, text = "Get in, I'll take you along",
        impact = "They follow you to your car", risk = "They need to know you" },
    { id = "T2_CAR_TRADE", ask = "trade", priority = 26, text = "Fuel for supplies, deal?",
        impact = "You pour fuel, they pay in supplies", risk = "Uses fuel from your can" },
    { id = "T2_CAR_DIRECTIONS", ask = "directions", priority = 28, text = "Which way are you headed? I know the road",
        impact = "Small talk that earns a little standing" },
}

function CT.register()
    for _, row in ipairs(CT.rows) do
        local def = { id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal",
            priority = row.priority, experiment = "talk2_cars", group = "T2_CAR_" .. row.ask,
            cooldownHours = CT.data.cooldown[row.ask], stances = { friendly = true, neutral = true, careful = true },
            tone = row.id == "T2_CAR_FUEL_REFUSE" and "risky" or nil, ask = row.ask,
            handler = function(...) return CT.handle(...) end }
        local base = CT.gateFor(row.ask)
        def.gate = function(ctx, self)
            ctx.row = self.id
            return base(ctx)
        end
        Hook.register(def)
    end
end

CT.handlers = {}

function CT.handle(def, record, shell, player, ctx, now)
    local handler = CT.handlers[def.id]
    if type(handler) ~= "function" then return nil end
    return handler(def, record, shell, player, ctx, now)
end

CT.register()

CT.lift = { opinion = 20, minutes = 10, range = 12, speed = 0.15 }
CT.liftRow = { id = "T2_CAR_LIFT", priority = 9, text = "Can I ride with you?",
    impact = "They let you ride in their car for a while", risk = "They need to like you" }

CT.liftLines = {
    ["T2_CAR_LIFT.ok"] = {
        any = { "Sure, hop in the back, we're not waiting long", "Yeah, get in, there's a seat in the back" },
        civ = { "Get in, it beats walking out here", "Climb in, quick, before something shows up" },
        out = { "Fine, back seat, and keep your hands where I can see them", "Get in the back and don't touch anything" },
        raid = { "Get in and keep your mouth shut", "Back seat, one wrong move and you walk" },
    },
    ["T2_CAR_LIFT.hostile"] = {
        any = { "You, in my car? Not a chance", "Keep walking, you're not getting in" },
    },
    ["T2_CAR_LIFT.opinion"] = {
        any = { "I don't know you well enough to let you in my car", "Nah, I don't trust you in there yet" },
        out = { "Earn it first, then we talk about rides", "You're not riding with us, not yet" },
    },
    ["T2_CAR_LIFT.nocar"] = {
        any = { "My ride's not here, can't help you", "The car's too far off, sorry" },
    },
    ["T2_CAR_LIFT.full"] = {
        any = { "No room, every seat's taken", "We're packed in, there's no seat left" },
    },
    ["T2_CAR_LIFT.moving"] = {
        any = { "We're rolling, wait till we stop", "Not now, we're on the move" },
    },
}

function CT.addLines()
    local lines = ProjectALife.FactionTalkLines
    if lines == nil or type(lines.sets) ~= "table" then return false end
    for key, set in pairs(CT.liftLines) do lines.sets[key] = set end
    return true
end

function CT.liftGate(ctx)
    return Hook.facts(ctx, "lift") ~= nil, "nolift"
end

function CT.registerLift()
    local row = CT.liftRow
    CT.addLines()
    return Hook.register({ id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal",
        priority = row.priority, experiment = "npc_car_lift", group = "T2_CAR_lift", cooldownHours = 0,
        stances = { friendly = true, neutral = true, careful = true },
        gate = function(ctx) return CT.liftGate(ctx) end,
        handler = function(...) return CT.handle(...) end })
end

CT.registerLift()

return CT
