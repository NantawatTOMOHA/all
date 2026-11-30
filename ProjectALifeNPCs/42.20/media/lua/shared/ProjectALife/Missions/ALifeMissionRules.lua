ProjectALife = ProjectALife or {}

local Rules = {}
ProjectALife.MissionRules = Rules

Rules.lawTokens = { "police", "sheriff", "ranger", "trooper", "prison" }
Rules.armorTokens = { "vest_bullet", "bulletvest", "cuirass", "bodyarmour", "bodyarmor", "riot" }

function Rules.call(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
    return nil
end

function Rules.has(text, tokens)
    for _, token in ipairs(tokens) do
        if string.find(text, token, 1, true) ~= nil then return true end
    end
    return false
end

function Rules.readPlayer(player)
    local r = { ok = player ~= nil, aiming = false, armed = false, ranged = false, bleeding = 0, health = 100,
        panic = 0, law = false, armor = false, rep = 0 }
    if player == nil then return r end
    local body = Rules.call(player, "getBodyDamage")
    r.health = tonumber(Rules.call(body, "getOverallBodyHealth")) or 100
    r.bleeding = tonumber(Rules.call(body, "getNumPartsBleeding")) or 0
    local item = Rules.call(player, "getPrimaryHandItem")
    if item ~= nil and type(instanceof) == "function" and instanceof(item, "HandWeapon")
            and Rules.call(item, "getFullType") ~= "Base.BareHands" then
        r.armed = true
        r.ranged = Rules.call(item, "isRanged") == true
    end
    r.aiming = r.armed and Rules.call(player, "isAiming") == true
    if CharacterStat ~= nil and CharacterStat.PANIC ~= nil then
        local stats = Rules.call(player, "getStats")
        if stats ~= nil and type(stats.get) == "function" then
            local ok, value = pcall(stats.get, stats, CharacterStat.PANIC)
            if ok then r.panic = tonumber(value) or 0 end
        end
    end
    local worn = Rules.call(player, "getWornItems")
    if worn ~= nil and type(worn.size) == "function" then
        for index = 0, worn:size() - 1 do
            local wornItem = Rules.call(worn, "getItemByIndex", index)
            local id = string.lower(tostring(Rules.call(wornItem, "getFullType") or ""))
            if Rules.has(id, Rules.lawTokens) then r.law = true end
            if Rules.has(id, Rules.armorTokens) then r.armor = true end
        end
    end
    local store = ProjectALife.StatusStore
    local rep = store ~= nil and type(store.reputation) == "table" and store.reputation.personal or nil
    if type(rep) == "table" then r.rep = tonumber(rep.score) or 0 end
    return r
end

function Rules.bluffChance(read, raidersLeft)
    local chance = 30
    if read.armed then chance = chance + (read.ranged and 18 or 6) end
    if read.armor then chance = chance + 10 end
    if (read.rep or 0) >= 40 then chance = chance + 12 elseif (read.rep or 0) <= -40 then chance = chance - 10 end
    if read.bleeding > 0 then chance = chance - 15 end
    if read.panic >= 45 then chance = chance - 15 end
    chance = chance - math.max(0, (tonumber(raidersLeft) or 4) - 2) * 5
    return math.max(5, math.min(85, chance))
end

function Rules.fill(text, vars)
    local out = string.gsub(tostring(text), "{(%w+)}", function(key)
        local value = vars ~= nil and vars[key] or nil
        if value == nil then return "" end
        return tostring(value)
    end)
    out = string.gsub(out, "%s+([%.,;:])", "%1")
    out = string.gsub(out, "%s%s+", " ")
    out = string.gsub(out, "^%s+", "")
    return (string.gsub(out, "%s+$", ""))
end

return Rules
