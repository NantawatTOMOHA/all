require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/MilOutfit/ALifeMilOutfitData"
require "ProjectALife/Records/ALifeOutfitOwnerDesigns"

ProjectALife = ProjectALife or {}
if ProjectALife.MilOutfit ~= nil then return ProjectALife.MilOutfit end

local Data = ProjectALife.MilOutfitData
local Mil = {
    byGroup = {},
    stats = { applied = 0, tower = 0, raiders = 0, owner = 0, skipped = 0, unknownItems = 0 },
    lastLook = nil,
}
ProjectALife.MilOutfit = Mil

Mil.defaultMix = { rifleman = 6, heavy = 2, scout = 2, sniper = 1, medic = 1, engineer = 1, officer = 1 }

function Mil.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Mil.hash(seed, purpose)
    local hash = 0
    local text = tostring(seed or "") .. ":" .. tostring(purpose)
    for index = 1, #text do hash = (hash * 31 + string.byte(text, index)) % 2147483647 end
    return hash
end

function Mil.rowFor(group)
    if string.sub(group, 1, 6) == "tower_" then return "miloutfit_tower" end
    if string.sub(group, 1, 7) == "raider_" then return "miloutfit_raiders" end
    return "miloutfit_designs"
end

function Mil.groupFor(factionId)
    return Data.factionGroup[tostring(factionId or "")]
end

function Mil.dayOf(actor)
    local memory = type(actor) == "table" and actor.memory or nil
    local day = type(memory) == "table" and tonumber(memory.loadoutDay) or nil
    if day ~= nil then return day end
    if type(getGameTime) == "function" then
        local ok, hours = pcall(function() return getGameTime():getWorldAgeHours() end)
        if ok and tonumber(hours) ~= nil then return math.floor(tonumber(hours) / 24) end
    end
    return 0
end

function Mil.owner()
    local owner = ProjectALife.OutfitOwnerDesigns
    return type(owner) == "table" and type(owner.designs) == "table" and owner.designs or {}
end

function Mil.ownerMatches(design, factionId, group, role)
    if type(design) ~= "table" or type(design.items) ~= "table" then return false end
    local hit = false
    if design.faction ~= nil then
        if type(design.faction) == "table" then
            for _, id in ipairs(design.faction) do
                if id == factionId then hit = true end
            end
        else
            hit = design.faction == factionId
        end
    elseif design.group ~= nil then
        hit = design.group == group
    end
    if not hit then return false end
    return design.role == nil or design.role == "any" or design.role == role
end

function Mil.ownerPool(factionId, group, role, day)
    local list = {}
    for _, design in ipairs(Mil.owner()) do
        if Mil.ownerMatches(design, factionId, group, role) then
            local from = tonumber(design.minDay) or 0
            local to = tonumber(design.maxDay) or Data.maxDay
            if day >= from and day <= to then list[#list + 1] = design end
        end
    end
    return list
end

function Mil.groupLooks(group, role)
    local cache = Mil.byGroup[group]
    if cache == nil then
        cache = {}
        for _, look in ipairs(Data.looks) do
            if look.group == group then
                cache[look.role] = cache[look.role] or {}
                local list = cache[look.role]
                list[#list + 1] = look
            end
        end
        Mil.byGroup[group] = cache
    end
    return cache[role]
end

function Mil.kitPercent(group, kit, day)
    if kit == 0 then return 100 end
    local name = Data.dayKitGroup[group]
    local table_ = name ~= nil and Data.dayKit[name] or nil
    if table_ == nil then return 100 end
    local row = table_[1]
    for _, candidate in ipairs(table_) do
        if day >= candidate[1] then row = candidate end
    end
    return row[kit + 1] or 0
end

function Mil.weighted(list, seed, purpose)
    local total = 0
    for _, entry in ipairs(list) do total = total + entry.w end
    if total <= 0 then return nil end
    local roll = (Mil.hash(seed, purpose) % 10000) / 10000 * total
    local run = 0
    for _, entry in ipairs(list) do
        run = run + entry.w
        if roll < run then return entry.v end
    end
    return list[#list].v
end

function Mil.pickLook(group, role, factionId, day, seed)
    local looks = Mil.groupLooks(group, role)
    if looks == nil then return nil end
    local palettes = Data.factionPalettes[factionId]
    local weighted, plain = {}, {}
    for _, look in ipairs(looks) do
        if day >= look.minDay and day <= look.maxDay then
            local bias = 1
            if palettes ~= nil then bias = palettes[look.palette] or 0.1 end
            local percent = Mil.kitPercent(group, look.kit, day)
            if percent > 0 and bias > 0 then weighted[#weighted + 1] = { v = look, w = look.weight * percent / 100 * bias } end
            plain[#plain + 1] = { v = look, w = look.weight }
        end
    end
    if #weighted == 0 then weighted = plain end
    return Mil.weighted(weighted, seed, "look:" .. group .. ":" .. role)
end

function Mil.towerRole(profile, seed)
    local id = tostring(profile.id or "")
    local key, index = string.match(id, "^alife_tw_(%a+)_(%d+)$")
    local towerData = ProjectALife.TowerWarData
    if key == nil or towerData == nil or type(towerData.spec) ~= "function" then return nil end
    local spec = towerData.spec(key)
    local member = spec ~= nil and spec.members[tonumber(index)] or nil
    local edge = ProjectALife.TowerWarEdge
    local kit = edge ~= nil and edge.lookKit(key, tonumber(index)) or nil
    local mix = member ~= nil and Data.towerKitRoles[kit or member[1]] or nil
    if mix == nil then return nil end
    local names = {}
    for name in pairs(mix) do names[#names + 1] = name end
    table.sort(names)
    local list = {}
    for _, name in ipairs(names) do list[#list + 1] = { v = name, w = mix[name] } end
    return Mil.weighted(list, seed, "towerrole")
end

function Mil.roleOf(profile, group, factionId, seed)
    local role = nil
    if string.sub(group, 1, 6) == "tower_" then role = Mil.towerRole(profile, seed) end
    local general = type(profile.general) == "table" and profile.general or {}
    if role == nil then
        local name = " " .. string.lower(tostring(general.name or "") .. " " .. tostring(profile.id or "")) .. " "
        for _, row in ipairs(Data.roleWords) do
            for _, word in ipairs(row[2]) do
                if role == nil and string.find(name, " " .. word, 1, true) ~= nil then role = row[1] end
            end
        end
    end
    local allowed = Data.groupRoles[group] or {}
    local function has(value)
        for _, name in ipairs(allowed) do
            if name == value then return true end
        end
        return false
    end
    if role == nil then
        local forced = Data.factionRole[factionId]
        if forced ~= nil and has(forced) and Mil.hash(seed, "roleforce") % 100 < (Data.factionRoleChance[factionId] or 0) then role = forced end
    end
    if role == nil then
        local mixList = {}
        local names = {}
        for name in pairs(Mil.defaultMix) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            if has(name) then mixList[#mixList + 1] = { v = name, w = Mil.defaultMix[name] } end
        end
        role = Mil.weighted(mixList, seed, "rolemix") or "rifleman"
    end
    local guard = 0
    while not has(role) and guard < 4 do
        role = Data.roleFallback[role] or "rifleman"
        guard = guard + 1
    end
    return role
end

function Mil.seasonItems(items, season, look)
    local copy = {}
    for slot, id in pairs(items) do copy[slot] = id end
    local dress = type(look) == "table" and look.dress == true
    if season == "summer" and not dress and not (type(look) == "table" and look.keepJacket == true) then
        local covered = copy.Top ~= nil or copy.Tshirt ~= nil or copy.FullSuit ~= nil
        for _, slot in ipairs(Data.summerDrop) do
            if slot ~= "Jacket" or covered then copy[slot] = nil end
        end
    elseif season == "winter" and copy.Hands == nil and copy.FullSuit ~= "Base.HazmatSuit" then
        copy.Hands = Data.winterGloves
    end
    return copy
end

function Mil.known(itemType)
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.itemKnown) == "function" then
        local ok, known = pcall(hydrator.itemKnown, itemType)
        return not ok or known == true
    end
    return true
end

function Mil.build(items, keep)
    local slots = {}
    for slot in pairs(items) do slots[#slots + 1] = slot end
    table.sort(slots)
    local entries = {}
    for _, entry in ipairs(keep or {}) do entries[#entries + 1] = entry end
    for _, slot in ipairs(slots) do
        local id = items[slot]
        if type(id) == "string" and id ~= "" and id ~= "none" then
            if Mil.known(id) then
                entries[#entries + 1] = { slot = slot, itemType = id }
            else
                Mil.stats.unknownItems = Mil.stats.unknownItems + 1
            end
        end
    end
    return entries
end

function Mil.eligible(plan, profile, actor)
    if type(plan) ~= "table" or type(plan.clothing) ~= "table" or type(profile) ~= "table" then return false end
    local memory = type(actor) == "table" and actor.memory or nil
    if type(memory) == "table" and (memory.person ~= nil or memory.visit ~= nil) then return false end
    local towerData = ProjectALife.TowerWarData
    if towerData ~= nil and type(towerData.isTowerId) == "function" and towerData.isTowerId(profile.id) then
        return not (type(profile.general) == "table" and profile.general.towerLook == true)
    end
    return profile.shippedProgression == true
end

function Mil.choose(profile, factionId, seed, day, season)
    local group = Mil.groupFor(factionId)
    local role = nil
    local pickedOwner = false
    local look = nil
    if group ~= nil then role = Mil.roleOf(profile, group, factionId, seed) end
    local ownerRole = role
    if ownerRole == nil then
        ownerRole = Mil.roleOf(profile, "army", factionId, seed)
    end
    local owned = Mil.ownerPool(factionId, group, ownerRole, day)
    if #owned > 0 then
        local list = {}
        for _, design in ipairs(owned) do list[#list + 1] = { v = design, w = tonumber(design.weight) or 10 } end
        local design = Mil.weighted(list, seed, "owner")
        if design ~= nil then
            look = { id = tostring(design.id or "owner"), group = group or "owner", role = ownerRole, items = design.items, dress = design.dress == true }
            pickedOwner = true
        end
    end
    if look == nil and group ~= nil and Mil.on(Mil.rowFor(group)) then
        look = Mil.pickLook(group, role, factionId, day, seed)
    end
    if look == nil then return nil end
    return look, pickedOwner, group
end

function Mil.applyPlan(plan, profile, actor)
    if not Mil.eligible(plan, profile, actor) then return plan end
    if not (Mil.on("miloutfit_designs") or Mil.on("miloutfit_tower") or Mil.on("miloutfit_raiders")) then return plan end
    local general = type(profile.general) == "table" and profile.general or {}
    local factionId = tostring(general.faction or plan.factionId or "")
    local seed = tostring(plan.appearanceSeed or (type(actor) == "table" and actor.uid) or profile.id or "")
    local day = Mil.dayOf(actor)
    local hydrator = ProjectALife.ProfileHydrator
    local season = nil
    if hydrator ~= nil and type(hydrator.seasonFor) == "function" and actor ~= nil then
        local ok, value = pcall(hydrator.seasonFor, actor)
        if ok then season = value end
    end
    local look, owned, group = Mil.choose(profile, factionId, seed, day, season)
    if look == nil then
        Mil.stats.skipped = Mil.stats.skipped + 1
        return plan
    end
    local items = Mil.seasonItems(look.items, season, look)
    local keep = {}
    for _, entry in ipairs(plan.clothing) do
        if type(entry) == "table" and entry.slot == "Back" then keep[#keep + 1] = entry end
    end
    local entries = Mil.build(items, keep)
    if #entries <= #keep then return plan end
    plan.clothing = entries
    if hydrator ~= nil and type(hydrator.renderOrder) == "function" then pcall(hydrator.renderOrder, plan.clothing) end
    plan.milOutfit = look.id
    Mil.lastLook = look.id
    Mil.stats.applied = Mil.stats.applied + 1
    if owned then
        Mil.stats.owner = Mil.stats.owner + 1
    elseif group ~= nil and string.sub(group, 1, 6) == "tower_" then
        Mil.stats.tower = Mil.stats.tower + 1
    elseif group ~= nil and string.sub(group, 1, 7) == "raider_" then
        Mil.stats.raiders = Mil.stats.raiders + 1
    end
    return plan
end

function Mil.qaLine()
    local s = Mil.stats
    return "[ALIFE-QA] MilOutfit: applied=" .. s.applied .. " tower=" .. s.tower .. " raiders=" .. s.raiders .. " owner=" .. s.owner
        .. " skipped=" .. s.skipped .. " unknownItems=" .. s.unknownItems .. " looks=" .. #Data.looks .. " last=" .. tostring(Mil.lastLook)
end

return Mil
