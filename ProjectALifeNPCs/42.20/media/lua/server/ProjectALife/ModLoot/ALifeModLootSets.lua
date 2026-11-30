require "ProjectALife/ModLoot/ALifeModLoot"

ProjectALife = ProjectALife or {}
if ProjectALife.ModLootSets ~= nil then return ProjectALife.ModLootSets end

local Data = ProjectALife.ModLootData
local ModLoot = ProjectALife.ModLoot
local Sets = { known = nil }
ProjectALife.ModLootSets = Sets

function Sets.roll(seed, tag, percent)
    return ModLoot.hash(tostring(seed) .. "|" .. tag) % 100 < (tonumber(percent) or 0)
end

function Sets.knownGroups()
    if Sets.known == nil then
        Sets.known = { Socks = true, Scarf = true, Neck = true, Belt = true, Holster = true, Webbing = true, Back = true }
        for _, group in pairs(Data.groupOfLocation) do Sets.known[group] = true end
    end
    return Sets.known
end

function Sets.groupOfEntry(entry)
    if type(entry) ~= "table" then return nil end
    if Sets.knownGroups()[tostring(entry.slot)] then return entry.slot end
    local info = ModLoot.clothing[tostring(entry.itemType)]
    return info ~= nil and info.group or nil
end

function Sets.have(entries)
    local have, bulky = {}, 0
    for _, entry in ipairs(entries) do
        local group = Sets.groupOfEntry(entry)
        if group ~= nil then have[group] = have[group] or entry end
        local info = type(entry) == "table" and ModLoot.clothing[tostring(entry.itemType)] or nil
        if info ~= nil and info.bulky then bulky = bulky + 1 end
    end
    return have, bulky
end

function Sets.authored(plan)
    return plan.lookMode == "kept" or plan.lookMode == "fixed"
end

function Sets.paletteScore(style, info)
    local palette = Data.palettes[style]
    if palette == nil or palette.patchwork == true then return 0 end
    local key = info.camo or info.colour
    if key == nil then return 0 end
    for _, colour in ipairs(palette) do
        if colour == key then return 8 end
    end
    return -10
end

function Sets.anchor(entries)
    local camo, colour = nil, nil
    for _, entry in ipairs(entries) do
        local info = type(entry) == "table" and ModLoot.clothing[tostring(entry.itemType)] or nil
        if info ~= nil then
            if camo == nil and info.camo ~= nil then camo = info.camo end
            if colour == nil and info.colour ~= nil and (info.group == "Top" or info.group == "Tshirt" or info.group == "Jacket" or info.group == "Pants") then
                colour = info.colour
            end
        end
    end
    return camo, colour
end

function Sets.accepts(info, ctx)
    if ctx.fallback[info.id] then return true end
    if (info.styles[ctx.style] or 0) > 0 then return true end
    if info.style ~= nil and info.style ~= ctx.style then return false end
    return Sets.paletteScore(ctx.style, info) >= 0
end

function Sets.pieceScore(info, ctx)
    local score = 10 + 12 * math.min(3, info.styles[ctx.style] or 0)
    score = score + Sets.paletteScore(ctx.style, info)
    local row = Data.styles[ctx.style]
    if row ~= nil and row.camo == true and info.camo ~= nil then score = score + 6 end
    if ctx.camo ~= nil and info.camo ~= nil then
        if info.camo == ctx.camo then score = score + 15 else score = score - 20 end
    elseif ctx.colour ~= nil and info.colour == ctx.colour and (info.group == "Top" or info.group == "Pants" or info.group == "Jacket") then
        score = score + 3
    end
    if Data.warmGroups[info.group] == true then
        if ModLoot.seasonFits(info, ctx.season) then score = score + 6 else score = score - 25 end
    end
    if ctx.fallback[info.id] then score = score + 6 end
    if info.bulky and ctx.bulky >= Data.maxBulky then score = score - 40 end
    return score + ModLoot.hash(ctx.seed .. "|" .. info.id) % 7
end

function Sets.context(plan, profile, actor, role, style, seed)
    local hydrator = ProjectALife.ProfileHydrator
    local season = nil
    if hydrator ~= nil and type(hydrator.seasonFor) == "function" and actor ~= nil then
        local ok, value = pcall(hydrator.seasonFor, actor)
        if ok then season = value end
    end
    local entries = plan.clothing
    local have, bulky = Sets.have(entries)
    local camo, colour = Sets.anchor(entries)
    local fallback = {}
    for _, key in ipairs({ style, "default" }) do
        local row = Data.fallbacks[key]
        if row ~= nil then
            for _, list in pairs(row) do
                for _, id in ipairs(list) do fallback[id] = true end
            end
        end
    end
    return { style = style, role = role, seed = seed, season = season, have = have, bulky = bulky, camo = camo, colour = colour,
        fallback = fallback, shipped = type(profile) == "table" and profile.shippedProgression == true }
end

function Sets.pool(group, ctx, modded)
    local list = {}
    local rows = { Data.fallbacks[ctx.style], Data.fallbacks.default }
    local seen = {}
    for _, row in ipairs(rows) do
        for _, id in ipairs(row ~= nil and row[group] or {}) do
            local info = ModLoot.clothing[id]
            if info ~= nil and not seen[id] and info.group == group then
                seen[id] = true
                list[#list + 1] = info
            end
        end
    end
    if modded then
        for _, info in ipairs(ModLoot.groupList(group)) do
            if not ModLoot.isVanilla(info.mod) and Sets.accepts(info, ctx) and ModLoot.seasonFits(info, ctx.season) then
                list[#list + 1] = info
            end
        end
    end
    return list
end

function Sets.collides(entries, id)
    local collisions = ProjectALife.OutfitCollisions
    if collisions == nil or type(collisions.group) ~= "function" or type(collisions.itemCollides) ~= "function" then return false end
    local ok, group = pcall(collisions.group)
    if not ok or group == nil then return false end
    local fine, clash = pcall(collisions.itemCollides, group, id, entries)
    return fine and clash == true
end

function Sets.pick(entries, group, ctx, modded, filter)
    local pool = Sets.pool(group, ctx, modded)
    if group == "Top" then
        for _, info in ipairs(Sets.pool("Tshirt", ctx, modded)) do pool[#pool + 1] = info end
    end
    local ranked = {}
    for _, info in ipairs(pool) do
        if filter == nil or filter(info) then ranked[#ranked + 1] = { info = info, score = Sets.pieceScore(info, ctx) } end
    end
    table.sort(ranked, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.info.id < b.info.id
    end)
    for index = 1, math.min(#ranked, 5) do
        local info = ranked[index].info
        if not Sets.collides(entries, info.id) then return info end
    end
    return nil
end

function Sets.insert(plan, group, info)
    plan.clothing[#plan.clothing + 1] = { slot = info.group, itemType = info.id }
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.renderOrder) == "function" then hydrator.renderOrder(plan.clothing) end
end

function Sets.complete(plan, ctx)
    local entries, have = plan.clothing, ctx.have
    local moddedOk = ModLoot.on("clothing")
    local added = 0
    local function fill(group)
        local info = Sets.pick(entries, group, ctx, moddedOk)
        if info == nil then return false end
        Sets.insert(plan, group, info)
        have[info.group] = entries[#entries]
        if info.bulky then ctx.bulky = ctx.bulky + 1 end
        added = added + 1
        return true
    end
    local torso = have.Top or have.Tshirt or have.Sweater or have.FullSuit
    local legs = have.Pants or have.FullSuit
    if torso == nil then fill("Top") end
    if legs == nil then fill("Pants") end
    if have.Shoes == nil then fill("Shoes") end
    if not Sets.authored(plan) then
        local row = Data.styles[ctx.style]
        local scale = ctx.shipped and Data.shippedAccessoryScale or 1
        if row ~= nil then
            local names = {}
            for group in pairs(row.groups) do names[#names + 1] = group end
            table.sort(names)
            for _, group in ipairs(names) do
                if have[group] == nil and Sets.roll(ctx.seed, "acc:" .. group, row.groups[group] * scale) then
                    fill(group)
                end
            end
        end
    end
    if added > 0 then ModLoot.stats.sets = ModLoot.stats.sets + 1 end
    return added
end

function Sets.shareCloth(plan, ctx)
    if not ctx.shipped or Sets.authored(plan) then return false end
    if not Sets.roll(ctx.seed, "mlc", Data.shareClothing) then return false end
    local candidates = {}
    for index, entry in ipairs(plan.clothing) do
        local group = Sets.groupOfEntry(entry)
        for _, allowed in ipairs(Data.shareGroups) do
            if allowed == group then candidates[#candidates + 1] = index end
        end
    end
    if #candidates == 0 then return false end
    local index = candidates[ModLoot.hash(ctx.seed .. "|mlc:slot") % #candidates + 1]
    local entry = plan.clothing[index]
    local current = ModLoot.clothing[tostring(entry.itemType)]
    if current == nil or not ModLoot.isVanilla(current.mod) then return false end
    local others = {}
    for position, other in ipairs(plan.clothing) do
        if position ~= index then others[#others + 1] = other end
    end
    local info = Sets.pick(others, current.group, ctx, true, function(candidate)
        return not ModLoot.isVanilla(candidate.mod) and math.abs(candidate.band - current.band) <= 1
    end)
    if info == nil then return false end
    entry.itemType = info.id
    entry.tint = nil
    ModLoot.stats.shares = ModLoot.stats.shares + 1
    return true
end

function Sets.shareWeapon(plan, profile, role, seed)
    if type(profile) ~= "table" or profile.shippedProgression ~= true or type(plan.weapons) ~= "table" then return false end
    local slot, current = nil, nil
    for _, name in ipairs({ "primary", "secondary" }) do
        local info = ModLoot.weapons[tostring(plan.weapons[name] or "")]
        if info ~= nil and info.ranged and ModLoot.isVanilla(info.mod) then slot, current = name, info break end
    end
    if slot == nil or not Sets.roll(seed, "mlw:" .. slot, Data.shareWeapons) then return false end
    local pool = {}
    for _, info in ipairs(ModLoot.weaponList(current.class)) do
        if info.ranged and not ModLoot.isVanilla(info.mod) and math.abs(info.tier - current.tier) <= 1 and ModLoot.rolePref(role, info.class) >= 0.5 then
            pool[#pool + 1] = info
        end
    end
    if #pool == 0 then return false end
    local pick = pool[ModLoot.hash(tostring(seed) .. "|mlw:pick") % #pool + 1]
    local old = plan.weapons[slot]
    plan.weapons[slot] = pick.id
    local fittings = plan.weaponAttachments
    if type(fittings) == "table" and fittings[old] ~= nil then
        local copy = {}
        for gun, parts in pairs(fittings) do
            if gun ~= old then copy[gun] = parts end
        end
        plan.weaponAttachments = copy
    end
    ModLoot.stats.shares = ModLoot.stats.shares + 1
    return true
end

function Sets.apply(plan, profile, actor, role, style)
    local seed = tostring(plan.appearanceSeed or (type(actor) == "table" and actor.uid) or "")
    if ModLoot.on("weapons") then Sets.shareWeapon(plan, profile, role, seed) end
    local entries = plan.clothing
    if type(entries) ~= "table" or #entries == 0 then return plan end
    if not ModLoot.on("clothing") and not ModLoot.on("sets") then return plan end
    local ctx = Sets.context(plan, profile, actor, role, style, seed)
    if ModLoot.on("clothing") then Sets.shareCloth(plan, ctx) end
    if ModLoot.on("sets") then
        ctx.have, ctx.bulky = Sets.have(plan.clothing)
        Sets.complete(plan, ctx)
    end
    return plan
end

return Sets
