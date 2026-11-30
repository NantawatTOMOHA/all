-- Functional Pallets (mod id BulkPallets) - configuration
-- Everything a server owner or modder is likely to tune lives in this file.

BulkPallets = BulkPallets or {}
BulkPallets.VERSION = "1.4.1"
BulkPallets.MODULE = "BulkPallets"

BulkPallets.Config = {
    -- Sprites that count as an empty pallet you can stack on.
    PalletSprites = {
        ["construction_01_5"] = true,
    },
    -- Also accept any object whose tile properties say CustomName = "Pallet"
    -- (catches other pallet rotations/variants without listing every sprite).
    MatchPalletByName = true,

    -- Max distance (tiles) between player and pallet when the server applies a transfer.
    MaxUseDistance = 3,

    -- true  = walk to the pallet and load / unload one item at a time, each
    --         with its own short progress bar. Stopping part way keeps every
    --         item already moved (recommended).
    -- false = instant transfer, player must already be within MaxUseDistance.
    UseTimedAction = true,
    TicksPerItem = 10,   -- length of each item's action; same pace as FastTransferTicks below (about 5 items a second)
    MinTicks = 10,
    MaxTicks = 6000,

    -- Speed up every inventory transfer in the game (loot panel, drag and
    -- drop, Transfer All, picking up / dropping on the floor) to at most
    -- FastTransferTicks per item. Transfers that are already quicker in
    -- vanilla keep their vanilla time. Timed actions run at roughly 50 ticks
    -- per second at normal game speed, so 10 = about 5 items per second.
    -- Lower = faster (1 = instant), higher = slower.
    -- Multiplayer: the server sets loot-panel transfer times, see README.
    FastTransfers = false,   -- default only: players turn it on in Sandbox Options
    FastTransferTicks = 10,

    -- Overlay texture pattern: material id, stage 1-4.
    Texture = "media/textures/BulkPallets_%s_%d.png",
    -- Mixed materials (barrels): one sprite per colour combination.
    MixTexture = "media/textures/BulkPallets_Barrel_%s.png",
    -- Materials drawn per item count (propane): material id, count.
    CountTexture = "media/textures/BulkPallets_%s_N%d.png",

    -- Barrel pallets store liquid: every barrel has its own container
    -- (BarrelLitres each), so each barrel can hold a different fluid. A barrel
    -- can't be taken off the pallet until its own liquid is emptied.
    FluidInBarrels = true,
    BarrelLitres = 200,
    -- Every liquid transfer in the game (pouring, filling, emptying) runs this
    -- many times faster than vanilla. 1 = vanilla speed.
    FluidTransferSpeed = 1,  -- default only: set in Sandbox Options (1 = vanilla)
    -- Metal barrels standing on their own in the world hold liquid too
    -- (LooseBarrelLitres each). Tiles listed in LooseBarrelTiles.
    LooseBarrelsHoldLiquid = true,
    -- The hidden object holding a barrel's liquid is built like a placed rain
    -- collector (an IsoThumpable), so plumbing mods such as LG Extended
    -- Plumbing can plumb barrels into a building's supply.
    ThumpableCompanions = true,
    LooseBarrelLitres = 800,
    LooseBarrelTiles = {
        ["crafted_01_32"] = true,                                   -- grey metal drum
        ["industry_01_22"] = true, ["industry_01_23"] = true,       -- orange barrel
        ["location_military_generic_01_6"] = true, ["location_military_generic_01_7"] = true,   -- light green
        ["location_military_generic_01_14"] = true, ["location_military_generic_01_15"] = true, -- dark green
    },
    -- Any other tile that picks up as one of these items counts as a barrel too.
    LooseBarrelItems = {
        ["Base.MetalDrum"] = true, ["Base.Mov_OrangeBarrel"] = true,
        ["Base.Mov_LightGreenBarrel"] = true, ["Base.Mov_DarkGreenBarrel"] = true,
    },
    -- Open-top metal drums (the lidless vanilla drum tiles, crafted from a
    -- Metal Drum or an Orange Barrel with a metal saw) work as rain
    -- collectors: OpenDrumLitres each, filling with rain like the vanilla
    -- collector barrels (RainFactor in BulkPallets_entities.txt). Drums with
    -- water in them show the "water inside" tile. Tile -> the tile to show
    -- when it holds water / when it's empty.
    OpenDrums = true,
    OpenDrumLitres = 800,
    OpenDrumTiles = {
        ["crafted_01_24"] = { wet = "crafted_01_25", dry = "crafted_01_24" }, -- grey
        ["crafted_01_25"] = { wet = "crafted_01_25", dry = "crafted_01_24" },
        ["crafted_01_28"] = { wet = "crafted_01_29", dry = "crafted_01_28" }, -- rusty
        ["crafted_01_29"] = { wet = "crafted_01_29", dry = "crafted_01_28" },
    },
    -- Backup rain filling, only used if the game itself isn't filling a drum
    -- that stands outside while it rains: litres per 10 minutes at full rain.
    OpenDrumBackupRain = 5,

    -- Loot-panel button icon; %s is "" for an empty pallet or "_<material id>".
    Icon = "media/textures/BulkPallets_Icon%s.png",

    -- Every vanilla pallet gets a "Pallet" container when its square loads, so
    -- it can be used like any other storage. false = only pallets you stack on.
    ContainerOnAllPallets = true,

    -- Game minutes between server checks that re-sync stack visuals
    -- after items were moved through the loot window.
    SweepEveryMinutes = 1,

    Debug = false,
}

-- Materials. `items` lists candidate full item types; any that do not exist in the
-- running game version are skipped automatically (and logged), so it is safe to
-- list several names. A pallet always holds exactly one item type at a time.
-- Stage rule: 1-3 split the partial range in thirds, stage 4 = exactly full.
BulkPallets.Materials = {
    { id = "Plank",      name = "Planks",       capacity = 100, items = { "Base.Plank" } },
    { id = "Metal",      name = "Metal Sheets", capacity = 100, items = { "Base.SheetMetal" } },
    -- Logs: 5 per layer, each layer turned 90 degrees, one sprite per log count
    { id = "Log",        name = "Logs",         capacity = 40,  items = { "Base.Log" }, perCount = true },
    { id = "Firewood",   name = "Firewood",     capacity = 100, items = { "Base.Firewood" } },
    -- Other metal sheets (small ones lie four to a layer)
    { id = "GoldSheet",  name = "Gold Sheets",   capacity = 100, items = { "Base.GoldSheet" } },
    { id = "SilverSheet", name = "Silver Sheets", capacity = 100, items = { "Base.SilverSheet" } },
    { id = "CopperSheet", name = "Copper Sheets", capacity = 100, items = { "Base.CopperSheet" } },
    { id = "SmallCopperSheet", name = "Small Copper Sheets", capacity = 100, items = { "Base.SmallCopperSheet" } },
    { id = "SmallMetal", name = "Small Metal Sheets", capacity = 100, items = { "Base.SmallSheetMetal" } },
    { id = "Stone",      name = "Stones",       capacity = 100, items = { "Base.Stone2" } },
    -- Large stones: a pyramid of 3x3, 2x2 and 1 on top, one sprite per stone.
    -- They're carried in both hands (heavy item), so they go on one at a
    -- time, straight from the hands, and come off into both hands.
    { id = "LargeStone", name = "Large Stones", capacity = 14,  items = { "Base.LargeStone" }, perCount = true, heavy = true },
    { id = "Brick",      name = "Bricks",       capacity = 100, items = { "Base.ClayBrick" } },
    { id = "StoneBrick", name = "Stone Bricks", capacity = 100, items = { "Base.StoneBlock" } },
    { id = "Gold",       name = "Gold Ingots",  capacity = 100, items = { "Base.GoldBar", "Base.SmallGoldBar" } },
    { id = "Silver",     name = "Silver Ingots", capacity = 100, items = { "Base.SilverBar", "Base.SmallSilverBar" } },
    { id = "Iron",       name = "Iron Ingots",   capacity = 100, items = { "Base.IronIngot" } },
    { id = "Steel",      name = "Steel Ingots",  capacity = 100, items = { "Base.SteelIngot" } },
    { id = "Copper",     name = "Copper Ingots", capacity = 100, items = { "Base.CopperIngot" } },
    { id = "Brass",      name = "Brass Ingots",  capacity = 100, items = { "Base.BrassIngot" } },
    -- Propane: 2 layers of 3x3 (vanilla tank size) with a board between, one sprite per tank
    { id = "Propane",    name = "Propane Tanks", capacity = 18,  items = { "Base.PropaneTank" }, perCount = true },

    -- Fuel cans: gas cans 3x3, jerry cans 3x3, one sprite per can. Each can keeps its own liquid
    -- (weight = can + a full load, for the pallet's weight rating).
    { id = "GasCan",     name = "Gas Cans",     capacity = 9,  items = { "Base.PetrolCan" }, perCount = true, weight = 11.6, fluidItems = true },
    { id = "JerryCan",   name = "Jerry Cans",   capacity = 9, items = { "Base.JerryCan" },  perCount = true, weight = 24,   fluidItems = true },

    -- Tree branches: tied bundles, stacked as a pyramid (1 / 3x2 / +2x2 / +1x2)
    { id = "Branch",     name = "Tree Branches", capacity = 60, items = { "Base.TreeBranch2" } },

    -- Paint: works like a chest - any colours together, up to 32 cans
    -- (4x4, two layers stacked lid on lid), one sprite per can.
    { id = "Paint", name = "Paint Cans", capacity = 32, perCount = true, mixed = true,
      items = { "Base.PaintBlack", "Base.PaintBlue", "Base.PaintBrown", "Base.PaintCyan", "Base.PaintGreen", "Base.PaintGrey",
                "Base.PaintLightBlue", "Base.PaintLightBrown", "Base.PaintOrange", "Base.PaintPink", "Base.PaintPurple",
                "Base.PaintRed", "Base.PaintTurquoise", "Base.PaintWhite", "Base.PaintYellow", "Base.PaintbucketEmpty" } },

    -- Pipes: two strapped bundles on the bottom, two across them on top.
    -- One item type per pallet (a Pipe pallet takes Pipes or Lead Pipes, not both).
    { id = "Pipe",       name = "Pipes",        capacity = 50, items = { "Base.Pipe", "Base.LeadPipe" } },
    { id = "MetalPipe",  name = "Metal Pipes",  capacity = 50, items = { "Base.MetalPipe" } },
    { id = "ClayPipe",   name = "Clay Pipes",   capacity = 50, items = { "Base.ClayPipeSegment", "Base.ClayPipeSegmentUnfired" } },

    -- Bags and sacks: 10 layers of 5 (2 lengthwise + 3 crosswise, alternating)
    { id = "SandBag",    name = "Sand Bags",     capacity = 50, items = { "Base.Sandbag" } },
    { id = "GravelBag",  name = "Gravel Bags",   capacity = 50, items = { "Base.Gravelbag" } },
    { id = "DirtBag",    name = "Dirt Bags",     capacity = 50, items = { "Base.Dirtbag" } },
    { id = "ClayBag",    name = "Clay Bags",     capacity = 50, items = { "Base.Claybag" } },
    { id = "CompostBag", name = "Compost Bags",  capacity = 50, items = { "Base.CompostBag" } },
    { id = "GrassBag",   name = "Grass Bags",    capacity = 50, items = { "Base.GrassBag" } },
    { id = "Fertilizer", name = "Fertilizer",    capacity = 50, items = { "Base.Fertilizer" } },
    { id = "AnimalFeed", name = "Animal Feed",   capacity = 50, items = { "Base.AnimalFeedBag" } },
    { id = "Plaster",    name = "Plaster Powder", capacity = 50, items = { "Base.PlasterPowder" } },
    { id = "Concrete",   name = "Concrete Powder", capacity = 50, items = { "Base.ConcretePowder" } },
    { id = "EmptySack",  name = "Empty Sandbags", capacity = 50, items = { "Base.EmptySandbag" } },

    -- Metal barrels: RETIRED from 1.4.0 (retired = true): they can no longer
    -- be stacked on pallets. The entry stays so pallets that already hold
    -- barrels in old saves still show them and let you take them off.
    -- 4 per pallet, colours can be mixed (mix = true); each
    -- barrel is drawn in its own colour.
    -- Barrels are furniture: one picked up from the world has its tile name as
    -- its item type (e.g. Base.industry_01_22), one from loot/crafting has the
    -- script name (e.g. Base.Mov_OrangeBarrel), so both are listed. Tile names
    -- aren't in the item scripts, hence anyType = true (skip the existence check).
    { id = "Barrel", name = "Metal Barrels", capacity = 4, retired = true, anyType = true, weight = 20, mix = true,
      items = {
        "Base.MetalDrum", "Base.crafted_01_32",
        "Base.Mov_OrangeBarrel", "Base.industry_01_22",
        "Base.Mov_DarkGreenBarrel", "Base.location_military_generic_01_14",
        "Base.Mov_LightGreenBarrel", "Base.location_military_generic_01_6",
      },
      -- item type -> colour letter used in the sprite name (M grey, O orange,
      -- D dark green, L light green), e.g. BulkPallets_Barrel_DMOO.png
      codes = {
        ["Base.MetalDrum"] = "M", ["Base.crafted_01_32"] = "M",
        ["Base.Mov_OrangeBarrel"] = "O", ["Base.industry_01_22"] = "O",
        ["Base.Mov_DarkGreenBarrel"] = "D", ["Base.location_military_generic_01_14"] = "D",
        ["Base.Mov_LightGreenBarrel"] = "L", ["Base.location_military_generic_01_6"] = "L",
      },
      labels = {
        ["Base.crafted_01_32"] = "Metal Drum", ["Base.industry_01_22"] = "Orange Barrel",
        ["Base.location_military_generic_01_14"] = "Dark Green Barrel",
        ["Base.location_military_generic_01_6"] = "Light Green Barrel",
      },
    },
}

-- Options players set in the game's Sandbox Options (page "Functional
-- Pallets", see media/sandbox-options.txt). They default to vanilla
-- behaviour; the Config values above are only used if no sandbox value exists.
function BulkPallets.option(name)
    local sv = SandboxVars and SandboxVars.BulkPallets
    if sv and sv[name] ~= nil then return sv[name] end
    return BulkPallets.Config[name]
end
