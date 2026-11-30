require "ProjectALife/Evolution/ALifeEvolutionData"

ProjectALife = ProjectALife or {}

local Data = ProjectALife.EvolutionData

if Data.tablesLoaded == true then return Data end
Data.tablesLoaded = true

Data.v2 = {
    baselineDays = { 8, 24, 50, 90, 150 },
    baselineCap = 4,
    baselineRolls = { 3, 6, 9, 12, 15 },
    nearCatchupRolls = 2,
    nearCatchupGapHours = 12,
    foundCap = 6,
    bagCap = 2,
    offSeasonWeight = 0.15,
    takeScore = 45,
    lootStageBonus = 0.15,
    lootBonusCap = 2,
    wornPerSearch = 1,
    worthCacheKeep = 160,
    soloCache = 400,
    soloEventCap = 12,
    gunScoreTier = 10,
    gunScoreAmmo = 4,
    swapMargin = 2,
    dryRounds = 6,
    sourceRadius = 60,
    sourceVehicleRadius = 8,
    refillGapMs = 20000,
    refillShare = 0.5,
    shareHours = 6,
    shareKeepAmmo = 0.6,
    shareKeepSupply = 1,
    shareAmmoMax = 24,
    shareSupplyMax = 2,
    nodeSlots = 6,
    nodeFreshHours = 10,
    friendBlocs = { law = "law", military = "military", rescue = "rescue", family = "family", civilian = "family", worker = "worker" },
    maxFightShift = 0.2,
}

Data.slotOfLocation = {
    shirt = "Top", shortsleeveshirt = "Top", jersey = "Top",
    tshirt = "Tshirt", tanktop = "Tshirt",
    pants = "Pants", pants_skinny = "Pants", pantsextra = "Pants",
    hat = "Hat", fullhat = "Hat", mask = "Mask", maskeyes = "Mask",
    shoes = "Shoes",
    jacket = "Jacket", jacket_bulky = "Jacket", jacket_down = "Jacket", jackethat = "Jacket", jackethat_bulky = "Jacket",
    jacketsuit = "Jacket",
    sweater = "Sweater", sweater_hat = "Sweater",
    torsoextravest = "Vest", torsoextravestbullet = "Vest",
    hands = "Hands", scarf = "Scarf", neck = "Scarf",
    beltextra = "Holster", torsoextra = "Apron", bathrobe = "Robe",
}

Data.takeSlots = {
    Top = true, Tshirt = true, Pants = true, Hat = true, Mask = true, Shoes = true, Jacket = true, Sweater = true,
    Vest = true, Hands = true, Scarf = true, Holster = true,
}

Data.coldWords = { "Scarf", "Gloves", "Wooly", "Beany", "WinterHat", "Padded", "SheepSkin", "Jumper", "Hoodie", "Sweater", "Poncho", "Hide" }
Data.hotWords = { "StrawHat", "Shorts", "Tshirt", "Tank" }
Data.protectiveSlots = { Vest = 1.0, Hat = 0.6, Forearms = 0.5, Knees = 0.4, Plating = 1.0 }
Data.warmSlots = { Jacket = 1.0, Sweater = 0.8, Hat = 0.5, Scarf = 0.5, Hands = 0.6, Pants = 0.3 }

Data.taste = {
    medical = { Sweater = 8, Jacket = 6, Hands = 6, Mask = 8, Top = 4 },
    police = { Vest = 14, Hat = 8, Jacket = 8, Pants = 6, Hands = 6 },
    army = { Vest = 16, Hat = 12, Jacket = 8, Holster = 10, Hands = 8, Shoes = 8 },
    raiders = { Vest = 14, Jacket = 10, Mask = 8, Hat = 6, Hands = 8 },
    settlers = { Jacket = 8, Hat = 6, Shoes = 8, Hands = 8, Pants = 4 },
    scavengers = { Hat = 10, Vest = 8, Hands = 10, Shoes = 8, Jacket = 6 },
    traders = { Jacket = 10, Hat = 6, Shoes = 8, Vest = 6 },
    firefighters = { Hat = 10, Hands = 10, Vest = 6, Jacket = 8 },
    generic = { Jacket = 6, Hat = 4, Shoes = 6, Hands = 4 },
    survivors = { Jacket = 8, Hat = 6, Shoes = 8, Hands = 8, Scarf = 4 },
    farmers = { Hat = 8, Shoes = 10, Hands = 8, Jacket = 6, Top = 4 },
    doctors = { Jacket = 8, Hands = 8, Mask = 8, Top = 6 },
    cult = { Mask = 8, Jacket = 6, Hat = 6, Hands = 4 },
}

Data.behaviour = {
    medical = { bold = -0.06, scav = 0.20, patrol = 0.02, cover = 0.40, dry = 1.0 },
    police = { bold = 0.08, scav = 0.05, patrol = 0.08, cover = 0.35, dry = 0.8 },
    army = { bold = 0.12, scav = 0.00, patrol = 0.08, cover = 0.50, dry = 0.6 },
    raiders = { bold = 0.16, scav = 0.10, patrol = 0.05, cover = 0.20, dry = 0.4 },
    settlers = { bold = -0.02, scav = 0.15, patrol = 0.00, cover = 0.25, dry = 1.0 },
    scavengers = { bold = 0.02, scav = 0.30, patrol = 0.03, cover = 0.25, dry = 0.9 },
    traders = { bold = -0.02, scav = 0.10, patrol = 0.02, cover = 0.25, dry = 1.0 },
    firefighters = { bold = 0.03, scav = 0.10, patrol = 0.03, cover = 0.20, dry = 0.9 },
    generic = { bold = 0.00, scav = 0.10, patrol = 0.03, cover = 0.20, dry = 0.8 },
    survivors = { bold = -0.04, scav = 0.25, patrol = 0.00, cover = 0.30, dry = 1.0 },
    farmers = { bold = -0.02, scav = 0.15, patrol = 0.00, cover = 0.20, dry = 1.0 },
    doctors = { bold = -0.08, scav = 0.15, patrol = 0.00, cover = 0.40, dry = 1.0 },
    cult = { bold = 0.06, scav = 0.05, patrol = 0.05, cover = 0.10, dry = 0.5 },
}
Data.behaviourStageScale = { [0] = 0, 0.2, 0.4, 0.6, 0.85, 1 }

local function one(slot, item, weight, stage)
    return { group = slot, parts = { { slot, item } }, w = weight, s = stage, x2 = true }
end

local function pair(group, a, b, weight, stage)
    return { group = group, parts = { a, b }, w = weight, s = stage, x2 = true }
end

local function gunRow(id, weight, stage)
    return { id, weight, stage, true }
end

Data.extraSupplies = {
    med = { "Base.AlcoholWipes", "Base.Antibiotics", "Base.Splint" },
    food = { "Base.Crackers", "Base.TinnedSoup", "Base.TunaTin", "Base.BeefJerky", "Base.CannedChili", "Base.Crisps" },
}

Data.extraMelee = {
    ["Base.HandAxe"] = 3, ["Base.Sledgehammer"] = 3, ["Base.PickAxe"] = 3, ["Base.WoodAxe"] = 4, ["Base.HuntingKnife"] = 3,
    ["Base.KitchenKnife"] = 2, ["Base.Scalpel"] = 2, ["Base.Scissors"] = 2,
}

Data.extra = {
    army = {
        cloth = {
            one("Hat", "Base.Hat_BeretArmy", 1, 2),
            one("Hat", "Base.Hat_BonnieHat_OliveDrab", 1, 3),
            one("Hat", "Base.Hat_SPHhelmet", 2, 3),
            one("Vest", "Base.Vest_BulletArmy", 2, 3),
            one("Vest", "Base.Vest_BulletOliveDrab", 2, 4),
            one("Holster", "Base.HolsterSimple_Green", 2, 2),
            one("Pants", "Base.Trousers_ArmyService", 1, 2),
            one("Shoes", "Base.Shoes_ArmyBoots", 2, 1),
            pair("Forearms", { "LeftForearm", "Base.Vambrace_BodyArmour_Left_Army" }, { "RightForearm", "Base.Vambrace_BodyArmour_Right_Army" }, 1, 5),
        },
        guns = { gunRow("Base.Pistol2", 1, 1), gunRow("Base.AssaultRifle", 2, 4) },
        tools = { "Base.HandAxe", "Base.HuntingKnife" },
    },
    police = {
        cloth = {
            one("Hat", "Base.Hat_BaseballCap_Police", 1, 1),
            one("Hat", "Base.Hat_Police_Grey", 1, 2),
            one("Hat", "Base.Hat_CrashHelmet_Police", 1, 3),
            one("Hat", "Base.Hat_RiotHelmet", 1, 4),
            one("Vest", "Base.Vest_BulletPolice", 2, 3),
            one("Top", "Base.Shirt_PoliceGrey", 1, 2),
            one("Pants", "Base.Trousers_PoliceGrey", 1, 2),
            one("Holster", "Base.HolsterDouble", 2, 2),
            one("Jacket", "Base.Jacket_Sheriff", 1, 2),
            pair("Forearms", { "LeftForearm", "Base.Vambrace_BodyArmour_Left_Police" }, { "RightForearm", "Base.Vambrace_BodyArmour_Right_Police" }, 1, 5),
        },
        guns = { gunRow("Base.Pistol", 2, 1), gunRow("Base.Pistol3", 1, 4) },
        tools = { "Base.HuntingKnife" },
    },
    medical = {
        cloth = {
            one("Jacket", "Base.Jacket_WhiteTINT", 2, 2),
            one("Hands", "Base.Gloves_WhiteTINT", 2, 1),
            one("Mask", "Base.Hat_DustMask", 2, 1),
            one("Shoes", "Base.Shoes_Wellies", 1, 2),
        },
        guns = {},
        tools = { "Base.Scalpel" },
    },
    raiders = {
        cloth = {
            one("Mask", "Base.Hat_RagBandanaMask", 2, 1),
            one("Mask", "Base.Hat_BandanaMask", 2, 2),
            one("Jacket", "Base.Jacket_Leather", 2, 2),
            one("Vest", "Base.Vest_Leather", 2, 2),
            one("Hat", "Base.Hat_BandanaTied", 1, 1),
            one("Hat", "Base.Hat_CrashHelmet", 1, 3),
        },
        guns = { gunRow("Base.Revolver", 2, 2) },
        tools = { "Base.Sledgehammer", "Base.PickAxe" },
    },
    settlers = {
        cloth = {
            one("Jacket", "Base.Jacket_HuntingCamo", 1, 2),
            one("Hat", "Base.Hat_WinterHat", 1, 2),
            one("Scarf", "Base.Scarf_White", 1, 3),
            one("Shoes", "Base.Shoes_HikingBoots", 2, 2),
        },
        guns = {},
        tools = { "Base.WoodAxe", "Base.HandAxe" },
    },
    scavengers = {
        cloth = {
            one("Hat", "Base.Hat_BicycleHelmet", 1, 2),
            one("Jacket", "Base.Jacket_Black", 1, 2),
            one("Vest", "Base.Vest_Foreman", 1, 2),
            one("Pants", "Base.Boilersuit", 1, 3),
        },
        guns = {},
        tools = { "Base.Sledgehammer", "Base.WoodAxe" },
    },
    traders = {
        cloth = {
            one("Hat", "Base.Hat_Cowboy", 1, 2),
            one("Jacket", "Base.Jacket_Leather", 1, 2),
            one("Shoes", "Base.Shoes_CowboyBoots", 1, 2),
        },
        guns = {},
        tools = { "Base.HuntingKnife" },
    },
    firefighters = {
        cloth = {
            one("Hat", "Base.Hat_Fireman", 2, 1),
            one("Jacket", "Base.Jacket_Fireman", 2, 2),
            one("Mask", "Base.Hat_DustMask", 1, 3),
        },
        guns = {},
        tools = { "Base.HandAxe", "Base.Sledgehammer" },
    },
    generic = {
        cloth = {
            one("Jacket", "Base.Jacket_LeatherBrown", 1, 2),
            one("Jacket", "Base.PonchoGreen", 1, 3),
            one("Hat", "Base.Hat_WoolyHat", 1, 3),
            one("Hat", "Base.Hat_BicycleHelmet", 1, 4),
            one("Hands", "Base.Gloves_LeatherGlovesBrown", 1, 2),
            one("Shoes", "Base.Shoes_BlackBoots", 1, 2),
            one("Pants", "Base.Trousers_Black", 1, 2),
        },
        guns = { gunRow("Base.Revolver", 1, 3) },
        tools = { "Base.WoodAxe", "Base.HandAxe" },
    },
}

Data.archetypes2 = {
    survivors = {
        label = "survivors", v2 = true,
        signature = {}, signatureSlots = { "Top", "Tshirt", "Jacket", "Pants" },
        bias = { med = 1.1, cloth = 1.3, food = 1.5, gun = 0.8, ammo = 0.8, tool = 1.2 },
        cloth = {
            one("Jacket", "Base.Jacket_PaddedDOWN", 2, 2),
            one("Jacket", "Base.PonchoGreen", 1, 2),
            one("Jacket", "Base.Jacket_HuntingCamo", 1, 3),
            one("Sweater", "Base.Jumper_RoundNeck", 2, 1),
            one("Sweater", "Base.HoodieDOWN_WhiteTINT", 2, 1),
            one("Shoes", "Base.Shoes_HikingBoots", 3, 1),
            one("Shoes", "Base.Shoes_WorkBoots", 2, 1),
            one("Shoes", "Base.Shoes_Wellies", 1, 2),
            one("Pants", "Base.Trousers_Denim", 2, 1),
            one("Hat", "Base.Hat_Beany", 2, 1),
            one("Hat", "Base.Hat_BaseballCap", 2, 1),
            one("Hat", "Base.Hat_WinterHat", 1, 3),
            one("Hands", "Base.Gloves_LeatherGloves", 2, 1),
            one("Scarf", "Base.Scarf_StripeBlackWhite", 1, 2),
            one("Vest", "Base.Vest_Hunting_Orange", 1, 3),
            one("Hat", "Base.Hat_BicycleHelmet", 1, 4),
        },
        guns = { { "Base.Revolver_Short", 3, 1, true }, { "Base.VarmintRifle", 1, 3, true }, { "Base.DoubleBarrelShotgun", 1, 3, true }, { "Base.Pistol", 1, 3, true } },
        tools = { "Base.Crowbar", "Base.Hammer", "Base.WoodAxe", "Base.HandAxe" },
    },
    farmers = {
        label = "farmers", v2 = true,
        signature = { "strawhat", "dungarees", "wellies" }, signatureSlots = { "Hat", "Pants", "Top" },
        bias = { med = 0.9, cloth = 1.1, food = 1.6, gun = 0.8, ammo = 0.8, tool = 1.5 },
        cloth = {
            one("Hat", "Base.Hat_StrawHat", 3, 1),
            one("Hat", "Base.Hat_Cowboy", 1, 2),
            one("Top", "Base.Shirt_Lumberjack", 3, 1),
            one("Top", "Base.Shirt_Denim", 2, 1),
            one("Pants", "Base.Dungarees", 3, 1),
            one("Pants", "Base.Trousers_Denim", 2, 1),
            one("Shoes", "Base.Shoes_Wellies", 3, 1),
            one("Shoes", "Base.Shoes_WorkBoots", 2, 1),
            one("Shoes", "Base.Shoes_CowboyBoots", 1, 3),
            one("Hands", "Base.Gloves_LeatherGlovesBrown", 3, 1),
            one("Jacket", "Base.Jacket_SheepSkin", 1, 3),
            one("Jacket", "Base.Jacket_PaddedDOWN", 2, 3),
            one("Vest", "Base.Vest_Hunting_CamoGreen", 1, 3),
            one("Hat", "Base.Hat_FishermanRainHat", 1, 2),
        },
        guns = { { "Base.VarmintRifle", 2, 1, true }, { "Base.DoubleBarrelShotgun", 3, 1, true }, { "Base.HuntingRifle", 1, 3, true }, { "Base.Revolver_Short", 1, 1, true } },
        tools = { "Base.Shovel", "Base.GardenHoe", "Base.Axe", "Base.Hammer", "Base.WoodAxe" },
    },
    doctors = {
        label = "doctors", v2 = true,
        signature = { "scrubs", "labcoat", "whitetint", "doctor" }, signatureSlots = { "Jacket", "Top", "Tshirt", "Pants" },
        bias = { med = 2.4, cloth = 1.0, food = 0.9, gun = 0.3, ammo = 0.4, tool = 0.8 },
        cloth = {
            one("Jacket", "Base.Jacket_WhiteTINT", 3, 1),
            one("Top", "Base.Shirt_Scrubs", 1, 1),
            one("Sweater", "Base.Jumper_VNeck", 2, 1),
            one("Hands", "Base.Gloves_WhiteTINT", 3, 1),
            one("Mask", "Base.Hat_DustMask", 2, 1),
            one("Shoes", "Base.Shoes_BlackBoots", 2, 1),
            one("Shoes", "Base.Shoes_WorkBoots", 1, 2),
            one("Jacket", "Base.Jacket_NavyBlue", 1, 2),
            one("Jacket", "Base.Jacket_PaddedDOWN", 1, 3),
            one("Hat", "Base.Hat_Beany", 1, 2),
            one("Scarf", "Base.Scarf_White", 1, 3),
        },
        guns = { { "Base.Revolver_Short", 2, 3, true }, { "Base.Pistol", 1, 4, true } },
        tools = { "Base.Scalpel", "Base.Scissors", "Base.Crowbar" },
    },
    cult = {
        label = "cult", v2 = true,
        signature = { "robe", "headsack", "bonemask", "deer" }, signatureSlots = { "Jacket", "Mask", "Hat", "Top" },
        bias = { med = 0.7, cloth = 1.2, food = 1.0, gun = 0.6, ammo = 0.6, tool = 1.2 },
        cloth = {
            one("Jacket", "Base.Jacket_Hide", 2, 1),
            one("Mask", "Base.Hat_BoneMask", 1, 2),
            one("Hat", "Base.Hat_HeadSack_Hide", 1, 2),
            one("Hat", "Base.Hat_DeerHeadress", 1, 3),
            one("Hands", "Base.Gloves_BoneGloves", 1, 3),
            one("Shoes", "Base.Shoes_BlackBoots", 2, 1),
            one("Pants", "Base.Trousers_Black", 2, 1),
            one("Top", "Base.Shirt_Denim", 1, 1),
            one("Jacket", "Base.Jacket_Black", 2, 2),
            one("Scarf", "Base.Scarf_StripeBlackWhite", 1, 2),
        },
        guns = { { "Base.Revolver_Short", 2, 2, true }, { "Base.DoubleBarrelShotgun", 1, 3, true } },
        tools = { "Base.Machete", "Base.HuntingKnife", "Base.Axe" },
    },
}

Data.wordsV2 = {
    { "survivors", "survivors" }, { "refugees", "survivors" }, { "drifters", "survivors" }, { "wanderers", "survivors" },
    { "nomads", "survivors" }, { "hermit", "survivors" }, { "stragglers", "survivors" },
    { "farm", "farmers" }, { "farmers", "farmers" }, { "ranch", "farmers" }, { "harvest", "farmers" }, { "orchard", "farmers" },
    { "herders", "farmers" }, { "grange", "farmers" },
    { "doctors", "doctors" }, { "doctor", "doctors" }, { "surgeons", "doctors" }, { "physicians", "doctors" },
    { "laboratory", "doctors" }, { "research", "doctors" },
    { "cult", "cult" }, { "sect", "cult" }, { "church", "cult" }, { "parish", "cult" }, { "cultists", "cult" },
    { "monks", "cult" }, { "congregation", "cult" },
}
Data.factionArchetypeV2 = {}

Data.creatorHook = { maxArchetypes = 12, maxRows = 40, maxFactions = 120 }

function Data.v2Each(visit)
    for key, spec in pairs(Data.extra) do visit("extra", key, spec) end
    for key, arch in pairs(Data.archetypes2) do visit("arch", key, arch) end
end

Data.views = {}

local function copyList(list)
    local result = {}
    for index = 1, #list do result[index] = list[index] end
    return result
end

local function indexRows(rows)
    for index = 1, #rows do
        local row = rows[index]
        row.id = row.group .. ":" .. row.parts[1][2]
        if Data.rowIndex[row.id] == nil then Data.rowIndex[row.id] = row end
    end
end

function Data.buildViews()
    Data.views = {}
    for key, arch in pairs(Data.archetypes2) do
        Data.archetypes[key] = Data.archetypes[key] or arch
        indexRows(arch.cloth)
        Data.rowsByArch[key] = Data.rowsByArch[key] or arch.cloth
    end
    for key, spec in pairs(Data.extra) do
        local base = Data.archetypes[key]
        if base ~= nil then
            indexRows(spec.cloth)
            local view = {}
            for field, value in pairs(base) do view[field] = value end
            view.cloth = copyList(base.cloth)
            local present = {}
            for index = 1, #view.cloth do present[view.cloth[index].id] = true end
            for index = 1, #spec.cloth do
                if present[spec.cloth[index].id] ~= true then
                    present[spec.cloth[index].id] = true
                    view.cloth[#view.cloth + 1] = spec.cloth[index]
                end
            end
            view.guns = copyList(base.guns)
            for index = 1, #spec.guns do view.guns[#view.guns + 1] = spec.guns[index] end
            view.tools = copyList(base.tools)
            for index = 1, #spec.tools do view.tools[#view.tools + 1] = spec.tools[index] end
            Data.views[key] = view
        end
    end
    for key, arch in pairs(Data.archetypes2) do
        Data.views[key] = arch
    end
    Data.archetypeOrder = {}
    for key in pairs(Data.archetypes) do Data.archetypeOrder[#Data.archetypeOrder + 1] = key end
    table.sort(Data.archetypeOrder)
end

Data.meleeV2 = Data.extraMelee

Data.buildViews()

function Data.itemIdsV2()
    local seen, list = {}, {}
    local function add(id)
        if type(id) == "string" and id ~= "" and seen[id] == nil then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    Data.v2Each(function(kind, key, spec)
        for _, row in ipairs(spec.cloth) do
            for _, part in ipairs(row.parts) do add(part[2]) end
        end
        for _, gun in ipairs(spec.guns) do add(gun[1]) end
        for _, tool in ipairs(spec.tools) do add(tool) end
    end)
    for id in pairs(Data.extraMelee) do add(id) end
    for _, kind in ipairs({ "med", "food" }) do
        for _, id in ipairs(Data.extraSupplies[kind]) do add(id) end
    end
    table.sort(list)
    return list
end

Data.registered = {}

local function cleanNumber(value, low, high, default)
    local number = tonumber(value)
    if number == nil then return default end
    return math.max(low, math.min(high, number))
end

local function cleanItem(value)
    if type(value) ~= "string" or string.match(value, "^[%w_]+%.[%w_]+$") == nil then return nil end
    return value
end

local function cleanRow(raw)
    if type(raw) ~= "table" or type(raw.group) ~= "string" or string.match(raw.group, "^[%w_]+$") == nil then return nil end
    local parts = {}
    if type(raw.parts) == "table" then
        for index = 1, math.min(2, #raw.parts) do
            local part = raw.parts[index]
            if type(part) == "table" and type(part[1]) == "string" and cleanItem(part[2]) ~= nil
                    and string.match(part[1], "^[%w_]+$") ~= nil then
                parts[#parts + 1] = { part[1], part[2] }
            end
        end
    elseif cleanItem(raw.item) ~= nil then
        parts[1] = { raw.group, raw.item }
    end
    if #parts == 0 then return nil end
    return { group = raw.group, parts = parts, w = cleanNumber(raw.w, 1, 5, 1), s = math.floor(cleanNumber(raw.s, 0, 5, 1)), x2 = true }
end

local function cleanStrings(list, limit, pattern)
    local result = {}
    if type(list) ~= "table" then return result end
    for index = 1, math.min(limit, #list) do
        if type(list[index]) == "string" and string.match(list[index], pattern) ~= nil then result[#result + 1] = list[index] end
    end
    return result
end

local function cleanArchetype(key, raw, problems)
    local arch = { label = type(raw.label) == "string" and raw.label or key, v2 = true }
    arch.signature = cleanStrings(raw.signature, 8, "^[%w_]+$")
    arch.signatureSlots = cleanStrings(raw.signatureSlots, 6, "^[%w_]+$")
    if #arch.signatureSlots == 0 then arch.signatureSlots = { "Top", "Jacket", "Pants" } end
    arch.bias = {}
    for _, name in ipairs({ "med", "cloth", "food", "gun", "ammo", "tool" }) do
        arch.bias[name] = cleanNumber(type(raw.bias) == "table" and raw.bias[name] or nil, 0, 4, 1)
    end
    arch.cloth = {}
    for index = 1, math.min(Data.creatorHook.maxRows, type(raw.cloth) == "table" and #raw.cloth or 0) do
        local row = cleanRow(raw.cloth[index])
        if row ~= nil then arch.cloth[#arch.cloth + 1] = row else problems[#problems + 1] = key .. ":cloth#" .. index end
    end
    arch.guns = {}
    for index = 1, math.min(12, type(raw.guns) == "table" and #raw.guns or 0) do
        local gun = raw.guns[index]
        if type(gun) == "table" and type(gun[1]) == "string" and Data.guns[gun[1]] ~= nil then
            arch.guns[#arch.guns + 1] = { gun[1], cleanNumber(gun[2], 1, 5, 1), math.floor(cleanNumber(gun[3], 0, 5, 1)), true }
        else
            problems[#problems + 1] = key .. ":gun#" .. index
        end
    end
    arch.tools = {}
    for _, tool in ipairs(cleanStrings(raw.tools, 8, "^[%w_]+%.[%w_]+$")) do
        if Data.melee[tool] ~= nil or Data.meleeV2[tool] ~= nil then arch.tools[#arch.tools + 1] = tool end
    end
    return arch
end

function Data.register(spec, source)
    local problems, accepted = {}, 0
    if type(spec) ~= "table" then return false, { "not_a_table" } end
    local count = 0
    for _ in pairs(Data.registered) do count = count + 1 end
    for key, raw in pairs(type(spec.archetypes) == "table" and spec.archetypes or {}) do
        if type(key) ~= "string" or string.match(key, "^[%w_]+$") == nil or type(raw) ~= "table" then
            problems[#problems + 1] = "bad_key"
        elseif Data.registered[key] == nil and count >= Data.creatorHook.maxArchetypes then
            problems[#problems + 1] = key .. ":too_many"
        else
            local arch = cleanArchetype(key, raw, problems)
            local existing = Data.archetypes[key]
            if existing ~= nil and existing.v2 ~= true and Data.registered[key] == nil then
                Data.extra[key] = { cloth = arch.cloth, guns = arch.guns, tools = arch.tools }
            else
                Data.archetypes2[key] = arch
                Data.archetypes[key] = arch
                Data.rowsByArch[key] = arch.cloth
            end
            if type(raw.taste) == "table" then
                Data.taste[key] = {}
                for slot, value in pairs(raw.taste) do
                    if type(slot) == "string" and Data.takeSlots[slot] == true then Data.taste[key][slot] = cleanNumber(value, 0, 20, 0) end
                end
            end
            if type(raw.behaviour) == "table" then
                Data.behaviour[key] = {
                    bold = cleanNumber(raw.behaviour.bold, -0.2, 0.2, 0), scav = cleanNumber(raw.behaviour.scav, 0, 0.4, 0.1),
                    patrol = cleanNumber(raw.behaviour.patrol, 0, 0.2, 0.03), cover = cleanNumber(raw.behaviour.cover, 0, 1, 0.2),
                    dry = cleanNumber(raw.behaviour.dry, 0, 2, 1),
                }
            end
            if Data.registered[key] == nil then count = count + 1 end
            Data.registered[key] = source or "register"
            accepted = accepted + 1
        end
    end
    local mapped = 0
    for factionId, key in pairs(type(spec.factions) == "table" and spec.factions or {}) do
        if mapped >= Data.creatorHook.maxFactions then
            problems[#problems + 1] = "too_many_factions"
            break
        end
        if type(factionId) == "string" and string.match(factionId, "^[%w_%-]+$") ~= nil and type(key) == "string"
                and Data.archetypes[key] ~= nil then
            Data.factionArchetypeV2[factionId] = key
            mapped = mapped + 1
        else
            problems[#problems + 1] = "faction:" .. tostring(factionId)
        end
    end
    Data.buildViews()
    return accepted > 0 or mapped > 0, problems
end

if type(ProjectALifeEvolutionTables) == "table" then Data.register(ProjectALifeEvolutionTables, "global") end

return Data
