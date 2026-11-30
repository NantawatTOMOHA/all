-- Trader goods (shared, pure): what visiting traders sell, what they pay for your things, and the stock roller.
-- Stock is never real items on an NPC: it is a list the server keeps (Services/TraderStock.lua), and an item is
-- only made when it's sold (HandGifts/TraderTrade.lua). Shared so the Trade window and the server price alike.
--   items   { fullType, kind, price, min, max, weight }: kind as GiftWorth.kind files the real item; price is
--           what one is worth to the trader (never below its gift worth, so buying and selling back always loses)
--   demand  kind -> how much they want your things of that kind; a kind they don't list is worth nothing to them
--           (every trader takes jewellery and watches, "valuables", for what they'll fetch later: never above what they
--           pay for the food, medicine or ammo they need)
-- What they pay for one of yours: its gift worth x demand x buyRate. What they ask for theirs: price x markup.
-- The rule that makes a buy-and-sell-back loop lose (tested): max(demand x buyRate) < the lowest markup.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
local J = ProjectALifeJimmy
local W = J.GiftWorth

local G = { buyRate = 0.6, demandCap = 1.5, gunsmithChance = 0.15,
    kinds = { "food", "medical", "ammo", "gun", "melee", "vice", "other", "valuables" },
    markup = { allied = 1.1, friendly = 1.25, neutral = 1.4 },   -- careful and hostile: no trade (gifts still help)
    order = { "food", "medic", "tools", "general", "gunsmith" } }
J.TraderGoods = G

G.archetypes = {
    food = { rows = { 8, 12 },
        demand = { medical = 1.5, ammo = 1.3, vice = 1.3, melee = 0.8, other = 0.4, food = 0.5, valuables = 0.4 },
        items = {
            { "Base.TinnedBeans", "food", 2, 2, 5, 3 }, { "Base.CannedCorn", "food", 2, 2, 5, 3 }, { "Base.CannedPeas", "food", 2, 2, 4, 2 },
            { "Base.CannedCarrots2", "food", 2, 1, 4, 2 }, { "Base.CannedPotato2", "food", 2, 1, 4, 2 }, { "Base.CannedTomato2", "food", 2, 1, 4, 2 },
            { "Base.CannedChili", "food", 2, 1, 4, 2 }, { "Base.CannedBolognese", "food", 2, 1, 3, 2 }, { "Base.TinnedSoup", "food", 2, 2, 4, 2 },
            { "Base.CannedMushroomSoup", "food", 2, 1, 3, 1 }, { "Base.CannedCornedBeef", "food", 2.5, 1, 3, 1 }, { "Base.CannedSardines", "food", 2, 1, 4, 2 },
            { "Base.TunaTin", "food", 2, 1, 4, 2 }, { "Base.CannedFruitCocktail", "food", 2, 1, 3, 1 }, { "Base.CannedPeaches", "food", 2, 1, 3, 1 },
            { "Base.CannedPineapple", "food", 2, 1, 3, 1 }, { "Base.WaterRationCan", "food", 2, 2, 5, 2 }, { "Base.Rice", "food", 3, 1, 2, 1 },
            { "Base.Pasta", "food", 3, 1, 2, 1 }, { "Base.DriedBlackBeans", "food", 3, 1, 2, 1 }, { "Base.OatsRaw", "food", 2.5, 1, 2, 1 },
            { "Base.Macandcheese", "food", 2, 1, 3, 1 }, { "Base.PeanutButter", "food", 2.5, 1, 2, 1 }, { "Base.Honey", "food", 3, 1, 2, 1 },
            { "Base.BeefJerky", "food", 2, 2, 4, 2 }, { "Base.GranolaBar", "food", 1.5, 2, 5, 2 }, { "Base.Crackers", "food", 1.5, 1, 3, 1 },
            { "Base.Chocolate", "food", 2, 1, 3, 1 }, { "Base.Sugar", "food", 2, 1, 2, 1 }, { "Base.Salt", "food", 2, 1, 2, 1 },
            { "Base.Coffee2", "food", 3, 1, 2, 1 }, { "Base.WaterBottle", "food", 2, 2, 4, 2 }, { "Base.PopBottle", "food", 1.5, 1, 3, 1 },
            { "Base.TinOpener", "other", 2, 1, 1, 1 },
        } },
    medic = { rows = { 7, 11 },
        demand = { food = 1.4, vice = 1.5, ammo = 1.2, other = 0.3, medical = 0.5, valuables = 0.4 },
        items = {
            { "Base.Bandage", "medical", 3, 3, 6, 4 }, { "Base.Bandaid", "medical", 3, 3, 6, 3 }, { "Base.AlcoholWipes", "medical", 3, 1, 3, 3 },
            { "Base.Disinfectant", "medical", 5, 1, 2, 2 }, { "Base.Pills", "medical", 4, 1, 2, 2 }, { "Base.PillsVitamins", "medical", 3, 1, 2, 2 },
            { "Base.PillsBeta", "medical", 4, 1, 2, 1 }, { "Base.PillsAntiDep", "medical", 4, 1, 2, 1 }, { "Base.PillsSleepingTablets", "medical", 4, 1, 2, 1 },
            { "Base.Antibiotics", "medical", 12, 1, 2, 1 }, { "Base.SutureNeedle", "medical", 5, 1, 3, 2 }, { "Base.SutureNeedleHolder", "medical", 5, 1, 1, 1 },
            { "Base.Tweezers", "medical", 4, 1, 1, 1 }, { "Base.Splint", "medical", 5, 1, 2, 1 }, { "Base.CottonBalls", "medical", 3, 1, 3, 2 },
            { "Base.Coldpack", "medical", 3, 1, 2, 1 }, { "Base.Gloves_Surgical", "medical", 3, 1, 2, 1 }, { "Base.Hat_SurgicalMask", "medical", 3, 1, 2, 1 },
            { "Base.Thread", "other", 1, 1, 2, 1 }, { "Base.Needle", "other", 1, 1, 2, 1 },
        } },
    tools = { rows = { 9, 13 },
        demand = { food = 1.4, medical = 1.2, ammo = 1.2, vice = 1.0, other = 0.8, melee = 0.8, valuables = 0.6 },
        items = {
            { "Base.Saw", "other", 6, 1, 1, 2 }, { "Base.GardenSaw", "other", 5, 1, 1, 1 }, { "Base.Hammer", "melee", 5, 1, 2, 3 },
            { "Base.Screwdriver", "melee", 3, 1, 2, 2 }, { "Base.Wrench", "melee", 4, 1, 1, 1 }, { "Base.PipeWrench", "melee", 5, 1, 1, 1 },
            { "Base.Crowbar", "melee", 8, 1, 1, 1 }, { "Base.HandAxe", "melee", 8, 1, 1, 1 }, { "Base.Axe", "melee", 10, 1, 1, 1 },
            { "Base.Shovel", "melee", 6, 1, 1, 1 }, { "Base.Sledgehammer", "melee", 12, 1, 1, 1 }, { "Base.Pliers", "other", 3, 1, 1, 1 },
            { "Base.Whetstone", "other", 3, 1, 1, 1 }, { "Base.DuctTape", "other", 3, 1, 3, 3 }, { "Base.Glue", "other", 2, 1, 2, 2 },
            { "Base.Woodglue", "other", 2, 1, 2, 1 }, { "Base.Twine", "other", 2, 1, 3, 2 }, { "Base.Rope", "other", 3, 1, 2, 2 },
            { "Base.Wire", "other", 2, 1, 2, 1 }, { "Base.BarbedWire", "other", 4, 1, 2, 1 }, { "Base.SheetMetal", "other", 4, 1, 3, 2 },
            { "Base.SmallSheetMetal", "other", 2, 2, 4, 2 }, { "Base.Hinge", "other", 2, 1, 3, 1 }, { "Base.Doorknob", "other", 2, 1, 2, 1 },
            { "Base.ElectronicsScrap", "other", 1, 2, 6, 2 }, { "Base.ElectricWire", "other", 2, 1, 3, 1 }, { "Base.Battery", "other", 2, 2, 4, 2 },
            { "Base.LightBulb", "other", 1, 1, 3, 1 }, { "Base.BlowTorch", "other", 10, 1, 1, 1 }, { "Base.WeldingRods", "other", 4, 1, 2, 1 },
            { "Base.Propane_Refill", "other", 6, 1, 1, 1 }, { "Base.Nails", "other", 0.5, 20, 60, 3 }, { "Base.Screws", "other", 0.5, 20, 40, 2 },
            { "Base.Tarp", "other", 4, 1, 2, 1 },
        } },
    general = { rows = { 9, 13 },
        demand = { food = 1.2, medical = 1.1, vice = 1.1, ammo = 1.0, other = 0.6, melee = 0.8, valuables = 0.8 },
        items = {
            { "Base.Soap2", "other", 2, 1, 3, 2 }, { "Base.Bleach", "other", 3, 1, 2, 1 }, { "Base.Toothbrush", "other", 1, 1, 2, 1 },
            { "Base.Razor", "other", 1, 1, 2, 1 }, { "Base.Sheet", "other", 2, 1, 3, 2 }, { "Base.BathTowel", "other", 2, 1, 2, 1 },
            { "Base.Candle", "other", 1, 2, 5, 2 }, { "Base.Matchbox", "other", 2, 1, 4, 3 }, { "Base.LighterDisposable", "other", 3, 1, 3, 2 },
            { "Base.HandTorch", "other", 5, 1, 1, 2 }, { "Base.FlashLight_AngleHead", "other", 5, 1, 1, 1 }, { "Base.Lantern_Hurricane", "other", 8, 1, 1, 1 },
            { "Base.Canteen", "other", 4, 1, 2, 1 }, { "Base.Sportsbottle", "other", 2, 1, 2, 1 }, { "Base.Pot", "other", 4, 1, 1, 1 },
            { "Base.Kettle", "other", 3, 1, 1, 1 }, { "Base.SleepingBag_Cheap_Blue_Packed", "other", 6, 1, 1, 1 }, { "Base.MuldraughMap", "other", 3, 1, 1, 1 },
            { "Base.WestpointMap", "other", 3, 1, 1, 1 }, { "Base.RosewoodMap", "other", 3, 1, 1, 1 }, { "Base.CarrotBagSeed2", "other", 3, 1, 2, 1 },
            { "Base.CabbageBagSeed2", "other", 3, 1, 2, 1 }, { "Base.TomatoBagSeed2", "other", 3, 1, 2, 1 }, { "Base.PotatoBagSeed2", "other", 3, 1, 2, 1 },
            { "Base.WalkieTalkie2", "other", 8, 1, 1, 1 }, { "Base.RadioRed", "other", 8, 1, 1, 1 }, { "Base.Book", "other", 2, 1, 2, 1 },
            { "Base.CigarettePack", "vice", 3, 1, 4, 2 }, { "Base.Whiskey", "vice", 4, 1, 2, 1 }, { "Base.TinnedBeans", "food", 2, 1, 3, 2 },
            { "Base.WaterBottle", "food", 2, 1, 3, 2 }, { "Base.Bandage", "medical", 3, 1, 3, 2 },
        } },
    gunsmith = { rows = { 8, 12 }, guns = true,
        demand = { food = 1.4, medical = 1.3, vice = 1.3, gun = 0.7, melee = 0.6, ammo = 0.6, valuables = 0.5 },
        items = {
            { "Base.Bullets9mmBox", "ammo", 15, 1, 3, 3 }, { "Base.Bullets45Box", "ammo", 15, 1, 2, 2 }, { "Base.Bullets38Box", "ammo", 15, 1, 2, 2 },
            { "Base.Bullets357Box", "ammo", 15, 1, 2, 1 }, { "Base.Bullets44Box", "ammo", 8, 1, 2, 1 }, { "Base.ShotgunShellsBox", "ammo", 8, 1, 3, 3 },
            { "Base.308Box", "ammo", 8, 1, 2, 2 }, { "Base.556Box", "ammo", 8, 1, 2, 2 }, { "Base.3030Box", "ammo", 8, 1, 2, 1 },
            { "Base.9mmClip", "ammo", 4, 1, 2, 2 }, { "Base.45Clip", "ammo", 4, 1, 2, 1 }, { "Base.556Clip", "ammo", 4, 1, 2, 1 },
            { "Base.M14Clip", "ammo", 4, 1, 2, 1 }, { "Base.x2Scope", "other", 5, 1, 1, 1 }, { "Base.x4Scope", "other", 8, 1, 1, 1 },
            { "Base.RedDot", "other", 6, 1, 1, 1 }, { "Base.GunLight", "other", 4, 1, 1, 1 }, { "Base.RecoilPad", "other", 3, 1, 1, 1 },
            { "Base.HuntingKnife", "melee", 4, 1, 1, 1 }, { "Base.Pistol", "gun", 14, 1, 1, 2 }, { "Base.Pistol2", "gun", 16, 1, 1, 1 },
            { "Base.Revolver_Short", "gun", 12, 1, 1, 1 }, { "Base.Revolver", "gun", 14, 1, 1, 1 }, { "Base.Shotgun", "gun", 18, 1, 1, 1 },
            { "Base.DoubleBarrelShotgun", "gun", 16, 1, 1, 1 }, { "Base.HuntingRifle", "gun", 20, 1, 1, 1 }, { "Base.VarmintRifle", "gun", 18, 1, 1, 1 },
        } },
}

-- Stock type by the faction's bloc (A-Life's FactionSpawnRules.blocOf); a gunsmith now and then anywhere (Traders_Guns).
G.byBloc = { family = { "food", "general" }, worker = { "tools", "general" }, rescue = { "medic", "food" },
    civilian = { "general", "food", "tools" } }

function G.archetypeKey(archetype) return "IGUI_ALJ_Traders_Archetype_" .. tostring(archetype) end

-- What one of theirs costs before markup: its price, never below its gift worth.
function G.valueOf(entry)
    local worth = W.worthOf(entry[1], entry[2])
    return math.max(tonumber(entry[3]) or 0, worth)
end

-- A resident trader's list (Residents/TraderShop.lua): an item type's entry in their archetype's goods, or nil.
function G.entryOf(archetype, fullType)
    local a = G.archetypes[archetype]
    for _, entry in ipairs(a and a.items or {}) do if entry[1] == fullType then return entry end end
    return nil
end

-- How many of one type a resident trader keeps on their list: twice the most a visit brings of their own goods (a
-- restock tops a row up to it), otherCap of anything else (what the base sold them).
G.otherCap = 6
function G.rowCap(archetype, fullType)
    local entry = G.entryOf(archetype, fullType)
    if entry ~= nil then return math.max(1, 2 * (tonumber(entry[5]) or 1)) end
    return G.otherCap
end

-- What one is worth to a resident trader when they sell it on: their own goods' price, else its gift worth (so a
-- buy-and-sell-back still loses: they pay at most demand x buyRate of that worth).
function G.resaleValue(fullType, kind, archetype)
    local entry = G.entryOf(archetype, fullType)
    if entry ~= nil then return G.valueOf(entry) end
    return (W.worthOf(fullType, kind or "other"))
end

function G.demandOf(archetype, kind)
    local a = G.archetypes[archetype]
    return a and tonumber(a.demand[kind]) or 0
end

-- The quote's wants: kind -> share of worth they pay (0 for kinds they won't take). Every kind is listed: the
-- window reads a missing kind as full worth.
function G.wants(archetype)
    local out = {}
    for _, kind in ipairs(G.kinds) do out[kind] = G.demandOf(archetype, kind) * G.buyRate end
    return out
end

function G.markupFor(label) return G.markup[tostring(label)] end

-- A stable roll in [0, 1) for this seed and step.
local function r01(seed, step) return J.hash01(tostring(seed) .. ":" .. tostring(step)) end

-- A visit's kind: "trader" unless it says otherwise. Old saves have no kind, so nil reads as a trader.
function G.isTrader(kind) return kind == nil or kind == "trader" end

-- The stock for a visit: { { fullType, kind, value, count, carrier }, ... }, the same for the same seed.
-- opts: scale (1 = 100 percent), guns (false: no guns), members (carriers, round-robin), exists(fullType) (false: skip
-- a type the game doesn't have, e.g. a removed mod's).
function G.roll(archetype, seed, opts)
    opts = opts or {}
    local a = G.archetypes[archetype]
    if a == nil then return {} end
    local scale = math.max(0.1, tonumber(opts.scale) or 1)
    local members = math.max(1, math.floor(tonumber(opts.members) or 1))
    local pool = {}
    for _, entry in ipairs(a.items) do
        local ok = not (entry[2] == "gun" and opts.guns == false)
        if ok and type(opts.exists) == "function" then ok = opts.exists(entry[1]) ~= false end
        if ok then pool[#pool + 1] = entry end
    end
    local lo, hi = a.rows[1], a.rows[2]
    local want = math.min(#pool, lo + math.floor(r01(seed, "rows") * (hi - lo + 1)))
    local out = {}
    for n = 1, want do
        local total = 0
        for _, entry in ipairs(pool) do total = total + entry[6] end
        local pick = r01(seed, "pick:" .. n) * total
        local index = #pool
        for i, entry in ipairs(pool) do
            pick = pick - entry[6]
            if pick < 0 then index = i break end
        end
        local entry = table.remove(pool, index)
        local count = entry[4] + math.floor(r01(seed, "n:" .. n) * (entry[5] - entry[4] + 1))
        count = math.max(1, math.floor(count * scale + 0.5))
        out[#out + 1] = { fullType = entry[1], kind = entry[2], value = G.valueOf(entry), count = count, carrier = ((n - 1) % members) + 1 }
    end
    return out
end

-- The stock type for a faction of this bloc: one of the bloc's, a gunsmith now and then (guns on), never the same
-- as last time at this base when there's another choice.
function G.pickArchetype(bloc, seed, last, guns)
    local choices = {}
    for _, id in ipairs(G.byBloc[tostring(bloc)] or G.byBloc.civilian) do choices[#choices + 1] = id end
    if guns ~= false and last ~= "gunsmith" and r01(seed, "gunsmith") < G.gunsmithChance then choices = { "gunsmith" } end
    local keep = {}
    for _, id in ipairs(choices) do if id ~= last then keep[#keep + 1] = id end end
    if #keep == 0 then keep = choices end
    return keep[math.floor(r01(seed, "archetype") * #keep) + 1]
end

return G
