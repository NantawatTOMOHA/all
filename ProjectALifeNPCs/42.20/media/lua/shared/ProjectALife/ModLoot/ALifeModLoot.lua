require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/ModLoot/ALifeModLootData"

ProjectALife = ProjectALife or {}
if ProjectALife.ModLoot ~= nil then return ProjectALife.ModLoot end

local Data = ProjectALife.ModLootData
local ModLoot = {
    adapters = {},
    state = "idle",
    phase = "scan",
    index = 0,
    queueIndex = 0,
    queue = {},
    list = nil,
    weapons = {},
    ammoItems = {},
    ammoLike = {},
    boxes = {},
    magazines = {},
    clothing = {},
    excluded = {},
    excludedMod = {},
    byGroup = {},
    byClass = {},
    byMod = {},
    blacklist = {},
    modOff = {},
    extraLocations = {},
    unknownLocs = {},
    logged = {},
    modOrder = {},
    counts = { scanned = 0, weapons = 0, ranged = 0, melee = 0, ammo = 0, magazines = 0, clothing = 0, excluded = 0, slices = 0, busyMs = 0, unverified = 0 },
    stats = { pickups = 0, equips = 0, sets = 0, shares = 0, ammoCredits = 0, faults = 0, swaps = 0 },
}
ProjectALife.ModLoot = ModLoot

function ModLoot.nowMs()
    if type(ModLoot.adapters.clock) == "function" then return ModLoot.adapters.clock() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.clock() * 1000)
end

function ModLoot.ask(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
    return nil
end

function ModLoot.on(kind)
    local experiments = ProjectALife.Experiments
    local row = Data.rows[kind]
    return experiments ~= nil and row ~= nil and experiments.enabled(row) == true
end

function ModLoot.anyOn()
    return ModLoot.on("weapons") or ModLoot.on("clothing") or ModLoot.on("sets")
end

function ModLoot.ready()
    return ModLoot.state == "done"
end

function ModLoot.active(kind)
    return ModLoot.state == "done" and ModLoot.on(kind)
end

function ModLoot.log(key, text)
    if ModLoot.logged[key] then return end
    ModLoot.logged[key] = true
    print("[ALIFE-MODLOOT] " .. text)
end

function ModLoot.text(value)
    if value == nil then return "" end
    if type(value) == "string" then return value end
    local text = tostring(value)
    if string.find(text, "@", 1, true) ~= nil then
        local named = ModLoot.ask(value, "toString")
        if type(named) == "string" and string.find(named, "@", 1, true) == nil then return named end
        return ""
    end
    return text
end

function ModLoot.words(text)
    local spaced = (string.gsub(tostring(text or ""), "(%l)(%u)", "%1 %2"))
    spaced = string.lower((string.gsub(spaced, "[^%w]+", " ")))
    local list, set = {}, {}
    for word in string.gmatch(spaced, "%S+") do
        list[#list + 1] = word
        set[word] = true
    end
    return list, set
end

function ModLoot.hash(text)
    local h = 7
    local s = tostring(text or "")
    for i = 1, #s do h = (h * 31 + string.byte(s, i)) % 2147483629 end
    return h
end

function ModLoot.calKey(name)
    local text = string.lower(tostring(name or ""))
    text = (string.gsub(text, "^.*[:%.]", ""))
    for _, word in ipairs({ "bullets", "bullet", "shells", "shell", "rounds", "round", "cartridge", "ammo", "carton", "box" }) do
        text = (string.gsub(text, word, ""))
    end
    text = (string.gsub(text, "[^%w]", ""))
    text = (string.gsub(text, "mm$", ""))
    if text == "" then return string.lower(tostring(name or "")) end
    return text
end

function ModLoot.bare(fullType)
    return string.lower((string.gsub(tostring(fullType or ""), "^.*%.", "")))
end

function ModLoot.groupOf(location)
    local text = string.lower(ModLoot.text(location))
    text = (string.gsub(text, "^[%w_]+:", ""))
    text = (string.gsub(text, "_", ""))
    return Data.groupOfLocation[text] or ModLoot.extraLocations[text], text
end

function ModLoot.modRow(modId)
    local row = ModLoot.byMod[modId]
    if row == nil then
        row = { id = modId, weapons = 0, ranged = 0, melee = 0, ammo = 0, magazines = 0, clothing = 0, excluded = 0, reasons = {} }
        ModLoot.byMod[modId] = row
        ModLoot.modOrder[#ModLoot.modOrder + 1] = modId
    end
    return row
end

function ModLoot.isVanilla(modId)
    return modId == nil or modId == "" or modId == Data.vanillaMod
end

function ModLoot.modOf(script)
    local modId = ModLoot.ask(script, "getModID")
    if type(modId) ~= "string" or modId == "" then return Data.vanillaMod end
    return modId
end

function ModLoot.exclude(full, modId, kind, reason)
    ModLoot.excluded[full] = reason
    ModLoot.excludedMod[full] = modId
    local row = ModLoot.modRow(modId)
    row.excluded = row.excluded + 1
    row.reasons[reason] = (row.reasons[reason] or 0) + 1
    ModLoot.counts.excluded = ModLoot.counts.excluded + 1
    return false
end

function ModLoot.fault(full, err)
    ModLoot.blacklist[full] = tostring(err or "fault")
    ModLoot.stats.faults = ModLoot.stats.faults + 1
    local prior = ModLoot.weapons[full] or ModLoot.clothing[full]
    ModLoot.excluded[full] = "fault"
    ModLoot.excludedMod[full] = prior ~= nil and prior.mod or ModLoot.excludedMod[full] or "unknown"
    ModLoot.weapons[full] = nil
    ModLoot.clothing[full] = nil
    ModLoot.log("fault:" .. tostring(full), "item blacklisted for the session: " .. tostring(full) .. " (" .. string.sub(tostring(err or "fault"), 1, 160) .. ")")
end

function ModLoot.readLines(name)
    local lines = ModLoot.adapters.readLines
    if type(lines) ~= "function" then
        if type(getFileReader) ~= "function" then return nil end
        lines = function(file)
            local ok, reader = pcall(getFileReader, file, false)
            if not ok or reader == nil then return nil end
            local out = {}
            while true do
                local line = reader:readLine()
                if line == nil then break end
                out[#out + 1] = line
            end
            reader:close()
            return out
        end
    end
    local ok, rows = pcall(lines, name)
    if ok and type(rows) == "table" then return rows end
    return nil
end

function ModLoot.loadToggles()
    ModLoot.modOff, ModLoot.extraLocations = {}, {}
    local off = 0
    for _, line in ipairs(ModLoot.readLines(Data.modsFile) or {}) do
        local key, value = string.match(tostring(line), "^%s*([^#=%s][^=]*)%s*=%s*(%a+)%s*$")
        if key ~= nil and string.lower(value) == "off" then
            ModLoot.modOff[(string.gsub(key, "%s+$", ""))] = true
            off = off + 1
        end
    end
    local valid = {}
    for _, group in pairs(Data.groupOfLocation) do valid[group] = true end
    for _, line in ipairs(ModLoot.readLines(Data.locationsFile) or {}) do
        local key, value = string.match(tostring(line), "^%s*([^#=%s][^=]*)%s*=%s*(%a+)%s*$")
        if key ~= nil and valid[value] == true then
            local normal = string.lower((string.gsub((string.gsub(key, "%s+$", "")), "_", "")))
            ModLoot.extraLocations[normal] = value
        end
    end
    return off
end

function ModLoot.reasonFor(script, full, mod, kind)
    local lowered = string.lower(mod)
    for _, pattern in ipairs(Data.ownMods) do
        if string.find(lowered, pattern, 1, true) ~= nil then return "own_item" end
    end
    local rarity = ProjectALife.LootRarity
    if rarity ~= nil and type(rarity.reserved) == "function" and rarity.reserved(full) then return "own_item" end
    if ModLoot.blacklist[full] ~= nil or Data.excludeExact[full] == true then return "blacklisted" end
    if ModLoot.modOff[mod] == true then return "mod_off" end
    if ModLoot.ask(script, "isHidden") == true then return "hidden" end
    if ModLoot.ask(script, "getObsolete") == true then return "obsolete" end
    local name = string.lower(tostring(ModLoot.ask(script, "getName") or full))
    local _, tokens = ModLoot.words(name)
    for _, word in ipairs(Data.excludeNames) do
        if tokens[word] == true then return "debug_item" end
    end
    for _, pattern in ipairs(Data.zombiePatterns) do
        if string.find(name, pattern) ~= nil then return "zombie_only" end
    end
    return nil
end

function ModLoot.colourOf(set, list)
    local colour, camo = nil, nil
    local isCamo = set.camo == true or set.camouflage == true or set.woodland == true or set.multicam == true
        or set.flecktarn == true or set.dcu == true or set.ghillie == true
    for _, word in ipairs(list) do
        if colour == nil and Data.colourWords[word] ~= nil then colour = Data.colourWords[word] end
        if isCamo and camo == nil and Data.camoWords[word] ~= nil then camo = Data.camoWords[word] end
    end
    if isCamo and camo == nil then camo = "camo_green" end
    return colour, camo
end

function ModLoot.styleScores(set)
    local scores, best, bestScore = {}, nil, 0
    for style, row in pairs(Data.styles) do
        local score = 0
        for _, word in ipairs(row.words) do
            if set[word] == true then score = score + 1 end
        end
        if score > 0 then
            scores[style] = score
            if score > bestScore then best, bestScore = style, score end
        end
    end
    return scores, best
end

function ModLoot.warmBand(value)
    value = tonumber(value) or 0
    if value < 0.15 then return 0 end
    if value < 0.35 then return 1 end
    if value < 0.6 then return 2 end
    return 3
end

function ModLoot.classifyClothing(script, full, mod, location, container)
    local group, normal = ModLoot.groupOf(location)
    if group == nil then
        ModLoot.unknownLocs[normal] = (ModLoot.unknownLocs[normal] or 0) + 1
        return ModLoot.exclude(full, mod, "clothing", "no_group")
    end
    local reference = ModLoot.ask(script, "getClothingItem")
    local hasReference = type(reference) == "string" and reference ~= ""
    if hasReference then
        local asset = ModLoot.ask(script, "getClothingItemAsset")
        if asset == nil then
            return ModLoot.exclude(full, mod, "clothing", "no_asset")
        end
        local ready = ModLoot.ask(asset, "isReady")
        if ready == false then
            ModLoot.counts.unverified = ModLoot.counts.unverified + 1
        elseif ModLoot.ask(asset, "hasModel") == false then
            return ModLoot.exclude(full, mod, "clothing", "no_mesh")
        end
    else
        local model = ModLoot.ask(script, "getWorldStaticModel") or ModLoot.ask(script, "getStaticModel")
        if type(model) ~= "string" or model == "" then return ModLoot.exclude(full, mod, "clothing", "no_model") end
    end
    local list, set = ModLoot.words(ModLoot.bare(full))
    local display = ModLoot.ask(script, "getDisplayName")
    if type(display) == "string" and display ~= "" then
        local more, moreSet = ModLoot.words(display)
        for _, word in ipairs(more) do
            list[#list + 1] = word
            set[word] = true
        end
        for word in pairs(moreSet) do set[word] = true end
    end
    local colour, camo = ModLoot.colourOf(set, list)
    local styles, bestStyle = ModLoot.styleScores(set)
    local warm = tonumber(ModLoot.ask(script, "getInsulation")) or 0
    local armour = 0
    if group == "Vest" or set.plate == true or set.kevlar == true or set.armor == true or set.armour == true or set.bulletproof == true then armour = 0.6 end
    local info = {
        id = full, mod = mod, group = group, loc = normal, warm = warm, wind = tonumber(ModLoot.ask(script, "getWindresist")) or 0,
        rain = tonumber(ModLoot.ask(script, "getWaterresist")) or 0, band = ModLoot.warmBand(warm), armour = armour,
        colour = colour, camo = camo, styles = styles, style = bestStyle, bag = container == true,
        bulky = Data.bulkyGroups[group] == true and warm >= 0.45,
    }
    ModLoot.clothing[full] = info
    local row = ModLoot.modRow(mod)
    row.clothing = row.clothing + 1
    ModLoot.counts.clothing = ModLoot.counts.clothing + 1
    return true
end

function ModLoot.scanOne(script)
    local full = ModLoot.ask(script, "getFullName")
    if type(full) ~= "string" or full == "" then return end
    ModLoot.counts.scanned = ModLoot.counts.scanned + 1
    local itemType = string.lower(ModLoot.text(ModLoot.ask(script, "getItemType")))
    local typeName = string.match(itemType, "[^:]*$") or ""
    local weapon = typeName == "weapon"
    local location, container = "", false
    if not weapon then
        if itemType == "" then
            local sprite = ModLoot.ask(script, "getWeaponSprite")
            weapon = ModLoot.ask(script, "isRanged") == true or (type(sprite) == "string" and sprite ~= "")
        end
        if not weapon then
            container = typeName == "container"
            if itemType == "" or container or typeName == "clothing" then
                location = ModLoot.text(ModLoot.ask(script, "getBodyLocation"))
            end
        end
    end
    if not weapon and location == "" then
        local category = string.lower(tostring(ModLoot.ask(script, "getDisplayCategory") or ""))
        if category == "ammo" or string.find(category, "ammo", 1, true) ~= nil then
            local list, set = ModLoot.words(ModLoot.bare(full))
            local key = ModLoot.calKey(full)
            local bucket = ModLoot.ammoLike[key]
            if bucket == nil then
                bucket = {}
                ModLoot.ammoLike[key] = bucket
            end
            bucket[#bucket + 1] = { id = full, bare = ModLoot.bare(full), mod = ModLoot.modOf(script) }
        end
        return
    end
    local mod = ModLoot.modOf(script)
    local reason = ModLoot.reasonFor(script, full, mod, weapon and "weapon" or "clothing")
    if reason ~= nil then
        ModLoot.exclude(full, mod, weapon and "weapon" or "clothing", reason)
        return
    end
    if weapon then
        local sprite = ModLoot.ask(script, "getWeaponSprite")
        local model = ModLoot.ask(script, "getStaticModel") or ModLoot.ask(script, "getWorldStaticModel")
        if (type(sprite) ~= "string" or sprite == "") and (type(model) ~= "string" or model == "") then
            ModLoot.exclude(full, mod, "weapon", "no_model")
            return
        end
        ModLoot.queue[#ModLoot.queue + 1] = { id = full, mod = mod, sprite = sprite }
        return
    end
    ModLoot.classifyClothing(script, full, mod, location, container)
end

function ModLoot.protectedScan(script)
    local ok, err = pcall(ModLoot.scanOne, script)
    if not ok then
        local full = ModLoot.ask(script, "getFullName")
        ModLoot.fault(type(full) == "string" and full or "?", err)
    end
end

function ModLoot.categorySet(item)
    local set = {}
    local list = ModLoot.ask(item, "getCategories")
    local size = list ~= nil and tonumber(ModLoot.ask(list, "size")) or 0
    for index = 0, size - 1 do
        local value = ModLoot.ask(list, "get", index)
        if value ~= nil then set[(string.gsub(string.lower(ModLoot.text(value)), "^[%w_]+:", ""))] = true end
    end
    return set
end

function ModLoot.rangedClass(facts)
    local reload = facts.reload
    for _, word in ipairs(Data.shellWords) do
        if string.find(reload, word, 1, true) ~= nil or string.find(facts.cal, word, 1, true) ~= nil then return "shotgun" end
    end
    if facts.range >= Data.sniperRange and facts.capacity <= Data.sniperMaxCapacity and string.find(reload, "bolt", 1, true) ~= nil then return "sniper" end
    if string.find(reload, "revolver", 1, true) ~= nil and not facts.twoHand then return "revolver" end
    if facts.twoHand then
        if Data.pistolCals[facts.cal] == true then return "smg" end
        return "rifle"
    end
    return "handgun"
end

function ModLoot.meleeClass(facts)
    local c = facts.categories
    if c.axe == true then return "axe" end
    if c.spear == true then return "spear" end
    if facts.twoHand and facts.weight >= Data.heavyWeight then return "heavy" end
    for _, name in ipairs({ "longblade", "smallblade", "blunt", "smallblunt", "improvised" }) do
        if c[name] == true then return Data.categoryClass[name] end
    end
    if facts.swing == "stab" then return "blade" end
    if facts.swing == "bat" then return "blunt" end
    if facts.swing == "heavy" or facts.twoHand then return "heavy" end
    return "melee_light"
end

function ModLoot.score(info)
    if info.ranged then
        local w = Data.rangedWeights
        local raw = w.damage * info.damage + w.range * info.range + w.capacity * math.sqrt(math.max(0, info.capacity))
            + w.condition * info.condition - w.noise * info.noise
        return math.max(0, raw * w.scale)
    end
    local w = Data.meleeWeights
    local raw = w.damage * info.damage + w.range * info.range + w.condition * info.condition - w.weight * info.weight
        + w.hits * info.hits
    return math.max(0, raw * w.scale)
end

function ModLoot.tierOf(score)
    local tier = 1
    for _, cut in ipairs(Data.tierCuts) do
        if score >= cut then tier = tier + 1 end
    end
    return tier
end

function ModLoot.instance(full)
    if type(ModLoot.adapters.instance) == "function" then return ModLoot.adapters.instance(full) end
    if type(instanceItem) ~= "function" then return nil end
    local ok, item = pcall(instanceItem, full)
    if ok then return item end
    return nil
end

function ModLoot.classifyWeapon(entry)
    local full, mod = entry.id, entry.mod
    local item = ModLoot.instance(full)
    if item == nil or ModLoot.ask(item, "IsWeapon") == false then return ModLoot.exclude(full, mod, "weapon", "no_instance") end
    local capacity = tonumber(ModLoot.ask(item, "getMaxAmmo")) or 0
    local ranged = ModLoot.ask(item, "isRanged") == true or capacity > 0
    local twoHand = ModLoot.ask(item, "isTwoHandWeapon") == true or ModLoot.ask(item, "isRequiresEquippedBothHands") == true
    local damage = tonumber(ModLoot.ask(item, "getMaxDamage")) or 0
    local info = {
        id = full, mod = mod, ranged = ranged, twoHand = twoHand, capacity = capacity, damage = damage,
        range = tonumber(ModLoot.ask(item, "getMaxRange")) or 0, condition = tonumber(ModLoot.ask(item, "getConditionMax")) or 0,
        noise = tonumber(ModLoot.ask(item, "getSoundRadius")) or 0, weight = tonumber(ModLoot.ask(item, "getActualWeight")) or 0,
        hits = tonumber(ModLoot.ask(item, "getMaxHitCount")) or 1, reload = string.lower(tostring(ModLoot.ask(item, "getWeaponReloadType") or "")),
        sprite = entry.sprite,
    }
    if ranged then
        if capacity <= 0 then return ModLoot.exclude(full, mod, "weapon", "no_capacity") end
        if damage < Data.minRangedDamage then return ModLoot.exclude(full, mod, "weapon", "no_damage") end
        local ammoType = ModLoot.ask(item, "getAmmoType")
        local key = type(ammoType) == "string" and ammoType or ModLoot.ask(ammoType, "getItemKey")
        if (type(key) ~= "string" or key == "") and ammoType ~= nil then key = ModLoot.text(ammoType) end
        if type(key) ~= "string" or key == "" then return ModLoot.exclude(full, mod, "weapon", "no_ammo_type") end
        info.ammoKey = key
        info.cal = ModLoot.calKey(key)
        local magazine = ModLoot.ask(item, "getMagazineType")
        if type(magazine) == "string" and magazine ~= "" then info.mag = magazine end
        local box = ModLoot.ask(item, "getAmmoBox")
        if type(box) == "string" and box ~= "" then info.box = box end
        info.class = ModLoot.rangedClass({ reload = info.reload, cal = info.cal, range = info.range, twoHand = twoHand, capacity = capacity })
    else
        if damage < Data.minMeleeDamage then return ModLoot.exclude(full, mod, "weapon", "no_damage") end
        local name = ModLoot.bare(full)
        local _, set = ModLoot.words(name)
        for _, word in ipairs(Data.toolNames) do
            if set[word] == true then return ModLoot.exclude(full, mod, "weapon", "tool_like") end
        end
        info.categories = ModLoot.categorySet(item)
        local swing = string.lower(tostring(ModLoot.ask(item, "getSwingAnim") or ""))
        if swing == "throw" then return ModLoot.exclude(full, mod, "weapon", "thrown") end
        info.class = ModLoot.meleeClass({ categories = info.categories, twoHand = twoHand, weight = info.weight, swing = swing })
    end
    info.family = Data.family[info.class]
    info.hold = Data.holdClass[info.class]
    info.score = ModLoot.score(info)
    info.tier = ModLoot.tierOf(info.score)
    ModLoot.weapons[full] = info
    return true
end

function ModLoot.protectedWeapon(entry)
    local ok, err = pcall(ModLoot.classifyWeapon, entry)
    if not ok then ModLoot.fault(entry.id, err) end
end

function ModLoot.findScript(name)
    if type(ModLoot.adapters.find) == "function" then return ModLoot.adapters.find(name) end
    local manager = type(getScriptManager) == "function" and getScriptManager() or nil
    if manager == nil or type(manager.FindItem) ~= "function" then return nil end
    local ok, script = pcall(manager.FindItem, manager, name)
    if ok then return script end
    return nil
end

function ModLoot.resolve(name)
    if type(name) ~= "string" or name == "" then return nil end
    if string.find(name, ".", 1, true) ~= nil and ModLoot.findScript(name) ~= nil then return name end
    local based = "Base." .. name
    if ModLoot.findScript(based) ~= nil then return based end
    if ModLoot.findScript(name) ~= nil then return name end
    return nil
end

function ModLoot.registerAmmo(full, cal, gun, kind)
    local row = ModLoot.ammoItems[full]
    if row == nil then
        local source = ModLoot.weapons[gun]
        row = { id = full, cal = cal, kind = kind, guns = {}, shell = source ~= nil and source.class == "shotgun" }
        ModLoot.ammoItems[full] = row
        ModLoot.counts.ammo = ModLoot.counts.ammo + 1
        local script = ModLoot.findScript(full)
        row.mod = script ~= nil and ModLoot.modOf(script) or Data.vanillaMod
        ModLoot.modRow(row.mod).ammo = ModLoot.modRow(row.mod).ammo + 1
    end
    row.guns[gun] = true
    return row
end

function ModLoot.boxKind(bare)
    for _, word in ipairs(Data.cartonWords) do
        if string.find(bare, word, 1, true) ~= nil then return "carton" end
    end
    for _, word in ipairs(Data.boxWords) do
        if string.find(bare, word, 1, true) ~= nil then return "box" end
    end
    return "loose"
end

function ModLoot.looseOf(bucket)
    if bucket == nil then return nil end
    for _, candidate in ipairs(bucket) do
        if ModLoot.boxKind(candidate.bare) == "loose" then return candidate.id end
    end
    return bucket[1] ~= nil and bucket[1].id or nil
end

function ModLoot.link()
    local dropped = {}
    for full, info in pairs(ModLoot.weapons) do
        if info.ranged then
            local resolved = ModLoot.resolve(info.ammoKey)
            local bucket = ModLoot.ammoLike[info.cal]
            if resolved == nil then resolved = ModLoot.looseOf(bucket) end
            if resolved == nil then
                dropped[#dropped + 1] = full
            else
                info.ammoItem = resolved
                if bucket ~= nil then
                    for _, candidate in ipairs(bucket) do
                        local kind = ModLoot.boxKind(candidate.bare)
                        ModLoot.registerAmmo(candidate.id, info.cal, full, kind)
                        if kind ~= "loose" then ModLoot.boxes[candidate.id] = kind end
                    end
                end
                ModLoot.registerAmmo(resolved, info.cal, full, ModLoot.boxKind(ModLoot.bare(resolved)))
                local boxId = ModLoot.resolve(info.box)
                if boxId ~= nil then
                    info.boxItem = boxId
                    ModLoot.registerAmmo(boxId, info.cal, full, ModLoot.boxKind(ModLoot.bare(boxId)) == "carton" and "carton" or "box")
                    ModLoot.boxes[boxId] = "box"
                end
                local magId = ModLoot.resolve(info.mag)
                if magId ~= nil then
                    info.magItem = magId
                    local mag = ModLoot.magazines[magId]
                    if mag == nil then
                        mag = { id = magId, cal = info.cal, capacity = info.capacity, guns = {} }
                        local script = ModLoot.findScript(magId)
                        mag.mod = script ~= nil and ModLoot.modOf(script) or info.mod
                        ModLoot.magazines[magId] = mag
                        ModLoot.counts.magazines = ModLoot.counts.magazines + 1
                        ModLoot.modRow(mag.mod).magazines = ModLoot.modRow(mag.mod).magazines + 1
                    end
                    mag.guns[full] = true
                end
            end
        end
    end
    for _, full in ipairs(dropped) do
        local info = ModLoot.weapons[full]
        ModLoot.weapons[full] = nil
        ModLoot.exclude(full, info.mod, "weapon", "no_ammo_item")
    end
    for full, info in pairs(ModLoot.weapons) do
        local row = ModLoot.modRow(info.mod)
        row.weapons = row.weapons + 1
        ModLoot.counts.weapons = ModLoot.counts.weapons + 1
        if info.ranged then
            row.ranged = row.ranged + 1
            ModLoot.counts.ranged = ModLoot.counts.ranged + 1
        else
            row.melee = row.melee + 1
            ModLoot.counts.melee = ModLoot.counts.melee + 1
        end
    end
end

function ModLoot.reset()
    ModLoot.weapons, ModLoot.ammoItems, ModLoot.ammoLike, ModLoot.boxes, ModLoot.magazines = {}, {}, {}, {}, {}
    ModLoot.clothing, ModLoot.excluded, ModLoot.byMod, ModLoot.modOrder, ModLoot.queue = {}, {}, {}, {}, {}
    ModLoot.excludedMod, ModLoot.byGroup, ModLoot.byClass, ModLoot.unknownLocs = {}, {}, {}, {}
    ModLoot.index, ModLoot.queueIndex, ModLoot.phase, ModLoot.list = 0, 0, "scan", nil
    ModLoot.counts = { scanned = 0, weapons = 0, ranged = 0, melee = 0, ammo = 0, magazines = 0, clothing = 0, excluded = 0, slices = 0, busyMs = 0, unverified = 0 }
end

function ModLoot.scriptList()
    if type(ModLoot.adapters.list) == "function" then return ModLoot.adapters.list() end
    local list = nil
    if type(getAllItems) == "function" then
        local ok, value = pcall(getAllItems)
        if ok then list = value end
    end
    if list == nil and type(getScriptManager) == "function" then
        list = ModLoot.ask(getScriptManager(), "getAllItems")
    end
    return list
end

function ModLoot.begin()
    ModLoot.reset()
    ModLoot.loadToggles()
    local list = ModLoot.scriptList()
    if list == nil or type(list.size) ~= "function" then
        ModLoot.state = "unavailable"
        return false
    end
    ModLoot.list = list
    ModLoot.total = tonumber(list:size()) or 0
    ModLoot.state = "scanning"
    ModLoot.startedMs = ModLoot.nowMs()
    if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" and ModLoot.adapters.manual ~= true then
        if not ModLoot.ticking then
            ModLoot.ticking = true
            Events.OnTick.Add(ModLoot.tick)
        end
    end
    return true
end

function ModLoot.finish()
    ModLoot.link()
    ModLoot.list = nil
    ModLoot.queue = {}
    ModLoot.state = "done"
    ModLoot.finishedMs = ModLoot.nowMs()
    print("[ALIFE-MODLOOT] classified weapons=" .. ModLoot.counts.weapons .. " ammo=" .. ModLoot.counts.ammo
        .. " magazines=" .. ModLoot.counts.magazines .. " clothing=" .. ModLoot.counts.clothing
        .. " excluded=" .. ModLoot.counts.excluded .. " slices=" .. ModLoot.counts.slices
        .. " busyMs=" .. ModLoot.counts.busyMs)
end

function ModLoot.step(budgetMs)
    if ModLoot.state ~= "scanning" then return true end
    local started = ModLoot.nowMs()
    local budget = tonumber(budgetMs) or Data.budgetMs
    local done = 0
    ModLoot.counts.slices = ModLoot.counts.slices + 1
    while ModLoot.state == "scanning" do
        if ModLoot.phase == "scan" then
            if ModLoot.index >= ModLoot.total then
                ModLoot.phase = "weapons"
            else
                local script = ModLoot.list:get(ModLoot.index)
                ModLoot.index = ModLoot.index + 1
                if script ~= nil then ModLoot.protectedScan(script) end
            end
        elseif ModLoot.phase == "weapons" then
            if ModLoot.queueIndex >= #ModLoot.queue then
                ModLoot.finish()
            else
                ModLoot.queueIndex = ModLoot.queueIndex + 1
                ModLoot.protectedWeapon(ModLoot.queue[ModLoot.queueIndex])
            end
        end
        done = done + 1
        if done % Data.checkEvery == 0 and ModLoot.nowMs() - started >= budget then break end
    end
    ModLoot.counts.busyMs = ModLoot.counts.busyMs + math.max(0, ModLoot.nowMs() - started)
    return ModLoot.state ~= "scanning"
end

function ModLoot.tick()
    if ModLoot.state ~= "scanning" then
        if ModLoot.ticking and type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Remove) == "function" then
            Events.OnTick.Remove(ModLoot.tick)
            ModLoot.ticking = false
        end
        return
    end
    local ok, err = pcall(ModLoot.step, Data.budgetMs)
    if not ok then
        ModLoot.state = "failed"
        ModLoot.log("tick", "classifier stopped: " .. string.sub(tostring(err), 1, 200))
    end
end

function ModLoot.boot()
    if not ModLoot.anyOn() then return false end
    if ModLoot.state == "scanning" or ModLoot.state == "done" then return false end
    return ModLoot.begin()
end

function ModLoot.weaponInfo(full)
    if ModLoot.state ~= "done" then return nil end
    return ModLoot.weapons[tostring(full or "")]
end

function ModLoot.clothInfo(full)
    if ModLoot.state ~= "done" then return nil end
    return ModLoot.clothing[tostring(full or "")]
end

function ModLoot.itemInfo(item)
    local full = ModLoot.ask(item, "getFullType")
    if type(full) ~= "string" then return nil, nil end
    return full, ModLoot.weapons[full] or ModLoot.clothing[full]
end

function ModLoot.isModded(full)
    local info = ModLoot.weapons[full] or ModLoot.clothing[full]
    if info ~= nil then return not ModLoot.isVanilla(info.mod) end
    local ammo = ModLoot.ammoItems[full] or ModLoot.magazines[full]
    if ammo ~= nil then return not ModLoot.isVanilla(ammo.mod) end
    return false
end

function ModLoot.rolePref(role, class)
    local row = Data.rolePrefs[role] or Data.rolePrefs.default
    local value = row[class]
    if value == nil then value = Data.rolePrefs.default[class] end
    return tonumber(value) or 1
end

function ModLoot.weaponScore(info, role)
    if info == nil then return 0 end
    return info.score * ModLoot.rolePref(role, info.class)
end

function ModLoot.weaponClass(item, full)
    if ModLoot.state ~= "done" or not ModLoot.on("weapons") then return nil end
    local info = ModLoot.weapons[tostring(full or "")]
    if info == nil or ModLoot.isVanilla(info.mod) then return nil end
    return info.hold
end

function ModLoot.rowRounds(row, item)
    if ModLoot.magazines[row.id] ~= nil then
        return math.max(0, math.floor(tonumber(ModLoot.ask(item, "getCurrentAmmoCount")) or 0))
    end
    if row.kind == "loose" then return 1 end
    local base = Data.boxRounds.other
    if row.shell == true then
        base = Data.boxRounds.shell
    elseif Data.pistolCals[row.cal] == true then
        base = Data.boxRounds.pistol
    else
        for _, word in ipairs(Data.shellWords) do
            if string.find(row.cal, word, 1, true) ~= nil then base = Data.boxRounds.shell end
        end
    end
    if row.kind == "carton" then return base * Data.cartonFactor end
    return base
end

function ModLoot.ammoRounds(item)
    if ModLoot.state ~= "done" or not ModLoot.on("weapons") or item == nil then return 0 end
    local full = ModLoot.ask(item, "getFullType")
    if type(full) ~= "string" then return 0 end
    local row = ModLoot.magazines[full] or ModLoot.ammoItems[full]
    if row == nil or ModLoot.isVanilla(row.mod) then return 0 end
    return ModLoot.rowRounds(row, item)
end

function ModLoot.fitsGun(full, gun)
    local ammo = ModLoot.ammoItems[full] or ModLoot.magazines[full]
    if ammo == nil or gun == nil then return false end
    return gun.cal == ammo.cal
end

function ModLoot.candidates(group, filter)
    local list = {}
    for full, info in pairs(ModLoot.clothing) do
        if info.group == group and (filter == nil or filter(info)) then list[#list + 1] = info end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function ModLoot.weaponCandidates(class, filter)
    local list = {}
    for full, info in pairs(ModLoot.weapons) do
        if info.class == class and (filter == nil or filter(info)) then list[#list + 1] = info end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function ModLoot.groupList(group)
    local list = ModLoot.byGroup[group]
    if list == nil then
        list = ModLoot.candidates(group)
        ModLoot.byGroup[group] = list
    end
    return list
end

function ModLoot.weaponList(class)
    local list = ModLoot.byClass[class]
    if list == nil then
        list = ModLoot.weaponCandidates(class)
        ModLoot.byClass[class] = list
    end
    return list
end

function ModLoot.seasonFits(info, season)
    local range = Data.seasonWarm[tostring(season)]
    if range == nil or Data.warmGroups[info.group] ~= true then return true end
    return info.warm >= range.min and info.warm <= range.max
end

function ModLoot.ammoFitsGun(item, gun)
    if ModLoot.state ~= "done" or not ModLoot.on("weapons") or item == nil or gun == nil then return nil end
    local ammoFull, gunFull = ModLoot.ask(item, "getFullType"), ModLoot.ask(gun, "getFullType")
    if type(ammoFull) ~= "string" or type(gunFull) ~= "string" then return nil end
    local row = ModLoot.ammoItems[ammoFull] or ModLoot.magazines[ammoFull]
    local info = ModLoot.weapons[gunFull]
    if row == nil or info == nil or not info.ranged then return nil end
    if ModLoot.isVanilla(row.mod) and ModLoot.isVanilla(info.mod) then return nil end
    return row.cal == info.cal
end

function ModLoot.clothFacts(itemId)
    local info = ModLoot.clothInfo(itemId)
    if info == nil or not ModLoot.on("clothing") then return nil, nil end
    return info.warm, info.armour
end

function ModLoot.dumpLines()
    local lines = {}
    local c = ModLoot.counts
    lines[1] = "state=" .. ModLoot.state .. " scanned=" .. c.scanned .. " weapons=" .. c.weapons .. " (ranged " .. c.ranged
        .. " melee " .. c.melee .. ") ammo=" .. c.ammo .. " magazines=" .. c.magazines .. " clothing=" .. c.clothing
        .. " excluded=" .. c.excluded .. " unverifiedMesh=" .. c.unverified .. " faults=" .. ModLoot.stats.faults
    local mods = {}
    for _, id in ipairs(ModLoot.modOrder) do mods[#mods + 1] = id end
    table.sort(mods)
    for _, id in ipairs(mods) do
        local row = ModLoot.byMod[id]
        local reasons = {}
        for reason, count in pairs(row.reasons) do reasons[#reasons + 1] = reason .. ":" .. count end
        table.sort(reasons)
        lines[#lines + 1] = "mod=" .. id .. " enabled=" .. (ModLoot.modOff[id] and "off" or "on") .. " weapons=" .. row.weapons
            .. " (ranged " .. row.ranged .. " melee " .. row.melee .. ") ammo=" .. row.ammo .. " magazines=" .. row.magazines
            .. " clothing=" .. row.clothing .. " excluded=" .. row.excluded
            .. (#reasons > 0 and (" [" .. table.concat(reasons, " ") .. "]") or "")
    end
    local unknown = {}
    for loc, count in pairs(ModLoot.unknownLocs) do unknown[#unknown + 1] = { loc = loc, count = count } end
    table.sort(unknown, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.loc < b.loc
    end)
    if #unknown > 0 then
        local shown = {}
        for index = 1, math.min(#unknown, 12) do shown[#shown + 1] = unknown[index].loc .. "=" .. unknown[index].count end
        lines[#lines + 1] = "unmapped body locations (add 'location=Group' to " .. Data.locationsFile .. "): " .. table.concat(shown, " ")
    end
    return lines
end

function ModLoot.qaLine()
    local c, s = ModLoot.counts, ModLoot.stats
    local modded = 0
    for _, id in ipairs(ModLoot.modOrder) do
        if not ModLoot.isVanilla(id) then modded = modded + 1 end
    end
    return "[ALIFE-QA] ModLoot: state=" .. ModLoot.state .. " weapons_classified=" .. c.weapons .. " clothing_classified=" .. c.clothing
        .. " pickups=" .. s.pickups .. " equips=" .. s.equips .. " set_completions=" .. s.sets .. " shares=" .. s.shares
        .. " ammoCredits=" .. s.ammoCredits .. " swaps=" .. s.swaps .. " moddedMods=" .. modded .. " excluded=" .. c.excluded .. " faults=" .. s.faults
end

if type(Events) == "table" and not ProjectALife.ModLootRegistered then
    ProjectALife.ModLootRegistered = true
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then Events.OnGameStart.Add(ModLoot.boot) end
    if Events.OnServerStarted ~= nil and type(Events.OnServerStarted.Add) == "function" then Events.OnServerStarted.Add(ModLoot.boot) end
end

return ModLoot
