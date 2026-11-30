require "ProjectALife/Records/ALifeWardrobeConflictData"

ProjectALife = ProjectALife or {}

local Conflicts = { exclusiveSet = nil, hideSet = nil, multiSet = nil, itemCache = {}, itemCount = 0, itemCap = 4096 }
ProjectALife.WardrobeConflicts = Conflicts

Conflicts.coverers = "base:mask base:maskeyes base:maskfull base:fullhat base:fullsuithead"
Conflicts.coverable = "base:makeup_fullface base:makeup_eyes base:makeup_eyesshadow base:makeup_lips"

function Conflicts.enabled()
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return true end
    return experiments.enabled("creatorcollide_fix") == true
end

function Conflicts.normalize(raw)
    if raw == nil or raw == false then return nil end
    local text = string.lower(tostring(raw))
    text = string.match(text, "^%s*(.-)%s*$")
    if text == "" or text == "nil" or text == "none" then return nil end
    if string.find(text, ":", 1, true) == nil then text = "base:" .. text end
    return text
end

function Conflicts.words(text)
    local list = {}
    for word in string.gmatch(tostring(text or ""), "%S+") do list[#list + 1] = word end
    return list
end

function Conflicts.build()
    if Conflicts.exclusiveSet ~= nil then return end
    local data = ProjectALife.WardrobeConflictData
    local exclusive, hides, multi = {}, {}, {}
    for location, others in pairs(data.exclusive) do
        local row = exclusive[location]
        if row == nil then
            row = {}
            exclusive[location] = row
        end
        for _, other in ipairs(Conflicts.words(others)) do row[other] = true end
    end
    for location, others in pairs(data.hides) do
        local row = hides[location]
        if row == nil then
            row = {}
            hides[location] = row
        end
        for _, other in ipairs(Conflicts.words(others)) do row[other] = true end
    end
    for _, over in ipairs(Conflicts.words(Conflicts.coverers)) do
        hides[over] = hides[over] or {}
        for _, under in ipairs(Conflicts.words(Conflicts.coverable)) do hides[over][under] = true end
    end
    for _, location in ipairs(Conflicts.words(data.multi)) do multi[location] = true end
    Conflicts.exclusiveSet, Conflicts.hideSet, Conflicts.multiSet = exclusive, hides, multi
end

function Conflicts.isMulti(location)
    Conflicts.build()
    return Conflicts.multiSet[Conflicts.normalize(location) or ""] == true
end

function Conflicts.conflict(first, second)
    first, second = Conflicts.normalize(first), Conflicts.normalize(second)
    if first == nil or second == nil then return false end
    Conflicts.build()
    if first == second then return Conflicts.multiSet[first] ~= true end
    local row = Conflicts.exclusiveSet[first]
    return row ~= nil and row[second] == true
end

function Conflicts.hides(over, under)
    over, under = Conflicts.normalize(over), Conflicts.normalize(under)
    if over == nil or under == nil then return false end
    Conflicts.build()
    local row = Conflicts.hideSet[over]
    return row ~= nil and row[under] == true
end

function Conflicts.classify(first, second)
    if Conflicts.conflict(first, second) then return "conflict" end
    if Conflicts.hides(first, second) then return "hides" end
    if Conflicts.hides(second, first) then return "hidden" end
    return nil
end

function Conflicts.itemLocation(fullType, services)
    if type(fullType) ~= "string" or fullType == "" or fullType == "none" then return nil end
    local cached = Conflicts.itemCache[fullType]
    if cached ~= nil then return cached or nil end
    local location = nil
    if services ~= nil and type(services.locationOf) == "function" then
        location = Conflicts.normalize(services.locationOf(fullType))
    end
    if location == nil and type(instanceItem) == "function" then
        local ok, item = pcall(instanceItem, fullType)
        if ok and item ~= nil then
            if type(item.getBodyLocation) == "function" then
                local fine, where = pcall(item.getBodyLocation, item)
                if fine then location = Conflicts.normalize(where) end
            end
            if location == nil and type(item.canBeEquipped) == "function" then
                local fine, where = pcall(item.canBeEquipped, item)
                if fine then location = Conflicts.normalize(where) end
            end
        end
    end
    if location == nil then
        local master = ProjectALife.ClothingMaster
        local rec = master ~= nil and master.get(fullType) or nil
        if rec ~= nil then location = Conflicts.normalize(rec.location) end
    end
    if Conflicts.itemCount >= Conflicts.itemCap then Conflicts.itemCache, Conflicts.itemCount = {}, 0 end
    Conflicts.itemCache[fullType] = location or false
    Conflicts.itemCount = Conflicts.itemCount + 1
    return location
end

function Conflicts.poolIds(pool)
    local list = {}
    for item in string.gmatch(tostring(pool or "") .. "|", "(.-)|") do
        item = string.match(item, "^%s*(.-)%s*$")
        if item ~= "" and item ~= "none" and item ~= "remove" then list[#list + 1] = item end
    end
    return list
end

function Conflicts.report(fullType, outfit, slot, services, location)
    local result = { conflicts = {}, hidden = {} }
    location = Conflicts.normalize(location) or Conflicts.itemLocation(fullType, services)
    if location == nil or type(outfit) ~= "table" then return result end
    local slots = {}
    for otherSlot in pairs(outfit) do slots[#slots + 1] = otherSlot end
    table.sort(slots)
    for _, otherSlot in ipairs(slots) do
        if otherSlot ~= slot then
            for _, id in ipairs(Conflicts.poolIds(outfit[otherSlot])) do
                local other = Conflicts.itemLocation(id, services)
                local kind = other ~= nil and Conflicts.classify(location, other) or nil
                if kind == "conflict" then
                    result.conflicts[#result.conflicts + 1] = { slot = otherSlot, id = id, location = other }
                elseif kind ~= nil then
                    result.hidden[#result.hidden + 1] = { slot = otherSlot, id = id, location = other, kind = kind }
                end
            end
        end
    end
    return result
end

function Conflicts.pick(fullType, outfit, slot, services)
    local report = Conflicts.report(fullType, outfit, slot, services)
    local pools, removed = {}, {}
    for otherSlot, pool in pairs(outfit) do pools[otherSlot] = pool end
    local drop = {}
    for _, hit in ipairs(report.conflicts) do
        drop[hit.slot] = drop[hit.slot] or {}
        drop[hit.slot][hit.id] = true
    end
    for otherSlot, ids in pairs(drop) do
        local keep = {}
        for _, id in ipairs(Conflicts.poolIds(outfit[otherSlot])) do
            if ids[id] then removed[#removed + 1] = { slot = otherSlot, id = id } else keep[#keep + 1] = id end
        end
        pools[otherSlot] = #keep > 0 and table.concat(keep, "|") or "none"
    end
    table.sort(removed, function(a, b)
        if a.slot ~= b.slot then return a.slot < b.slot end
        return a.id < b.id
    end)
    return pools, removed, report
end

return Conflicts
