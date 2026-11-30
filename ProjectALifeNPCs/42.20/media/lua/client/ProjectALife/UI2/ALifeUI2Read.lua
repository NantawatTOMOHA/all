require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Read = { cache = {}, everyMs = 250 }
ProjectALife.UI2Read = Read

Read.lawTokens = { "police", "sheriff", "ranger", "trooper", "prison" }
Read.armyTokens = { "army", "military", "fatigue", "ghillie" }
Read.armorTokens = { "vest_bullet", "bulletvest", "cuirass", "bodyarmour", "bodyarmor", "riot" }
Read.stanceBase = { friendly = 8, neutral = 16, careful = 45, hostile = 80 }

function Read.call(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
    return nil
end

function Read.stat(player, name)
    if CharacterStat == nil or CharacterStat[name] == nil then return 0 end
    local stats = Read.call(player, "getStats")
    if stats == nil or type(stats.get) ~= "function" then return 0 end
    local ok, value = pcall(stats.get, stats, CharacterStat[name])
    return ok and tonumber(value) or 0
end

function Read.has(text, tokens)
    for _, token in ipairs(tokens) do
        if string.find(text, token, 1, true) ~= nil then return true end
    end
    return false
end

function Read.outfit(player)
    local result = { law = false, army = false, armor = false, blood = 0 }
    local worn = Read.call(player, "getWornItems")
    if worn == nil or type(worn.size) ~= "function" then return result end
    local total, count = 0, 0
    for index = 0, worn:size() - 1 do
        local item = Read.call(worn, "getItemByIndex", index)
        if item ~= nil then
            local id = string.lower(tostring(Read.call(item, "getFullType") or ""))
            if Read.has(id, Read.lawTokens) then result.law = true end
            if Read.has(id, Read.armyTokens) then result.army = true end
            if Read.has(id, Read.armorTokens) then result.armor = true end
            local blood = tonumber(Read.call(item, "getBloodlevel"))
            if blood ~= nil then total, count = total + blood, count + 1 end
        end
    end
    if count > 0 then result.blood = total / count end
    return result
end

function Read.weapon(player)
    local item = Read.call(player, "getPrimaryHandItem")
    if item == nil or type(instanceof) ~= "function" or not instanceof(item, "HandWeapon") then return nil end
    if Read.call(item, "getFullType") == "Base.BareHands" then return nil end
    return { name = tostring(Read.call(item, "getDisplayName") or ""), ranged = Read.call(item, "isRanged") == true }
end

function Read.reputation()
    local store = ProjectALife.StatusStore
    local rep = store ~= nil and type(store.reputation) == "table" and store.reputation.personal or nil
    if type(rep) ~= "table" then return nil end
    return { level = rep.level, band = rep.band, score = tonumber(rep.score) }
end

function Read.player(num)
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local cached = Read.cache[num or 0]
    if cached ~= nil and now - cached.at < Read.everyMs and now >= cached.at then return cached end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(num or 0) or nil
    local r = { at = now, ok = player ~= nil }
    if player ~= nil then
        local body = Read.call(player, "getBodyDamage")
        r.panic = Read.stat(player, "PANIC")
        r.stress = Read.stat(player, "STRESS")
        r.pain = Read.stat(player, "PAIN")
        r.health = tonumber(Read.call(body, "getOverallBodyHealth")) or 100
        r.bleeding = tonumber(Read.call(body, "getNumPartsBleeding")) or 0
        r.weapon = Read.weapon(player)
        r.armed = r.weapon ~= nil
        r.aiming = r.armed and Read.call(player, "isAiming") == true
        r.outfit = Read.outfit(player)
        r.rep = Read.reputation()
    end
    Read.cache[num or 0] = r
    return r
end

function Read.tension(stance, opinion, p, surrendered)
    local t = Read.stanceBase[stance or ""] or 30
    t = t - (tonumber(opinion) or 0) * 0.22
    if p ~= nil and p.ok then
        if p.aiming then t = t + (p.weapon.ranged and 34 or 18)
        elseif p.armed then t = t + (p.weapon.ranged and 12 or 6) end
        if p.outfit.blood >= 40 then t = t + 6 end
    end
    if surrendered then t = t - 20 end
    return math.max(0, math.min(100, t))
end

function Read.tensionWord(t)
    local Text = ProjectALife.Text
    if t < 20 then return Text.ui("Calm") end
    if t < 45 then return Text.ui("Wary") end
    if t < 70 then return Text.ui("Tense") end
    return Text.ui("About to snap")
end

function Read.factors(p)
    local Text = ProjectALife.Text
    local list = {}
    if p == nil or not p.ok then return list end
    if p.aiming then
        list[#list + 1] = { label = Text.ui("Aiming"), kind = "order", tip = Text.ui("Reads as a threat") }
    elseif p.armed then
        list[#list + 1] = { label = p.weapon.ranged and Text.ui("Gun out") or Text.ui("Armed"), kind = "risky" }
    end
    if p.bleeding > 0 then
        list[#list + 1] = { label = Text.ui("Bleeding"), kind = "order" }
    elseif p.health < 55 then
        list[#list + 1] = { label = Text.ui("Hurt"), kind = "risky" }
    end
    if p.panic >= 45 then
        list[#list + 1] = { label = Text.ui("Shaking"), kind = "risky", tip = Text.ui("Confirming takes longer") }
    end
    if p.outfit.law then
        list[#list + 1] = { label = Text.ui("Uniform"), kind = "police" }
    elseif p.outfit.army then
        list[#list + 1] = { label = Text.ui("Fatigues"), kind = "military" }
    end
    if p.outfit.armor then
        list[#list + 1] = { label = Text.ui("Armour"), kind = "military" }
    end
    if p.outfit.blood >= 40 then
        list[#list + 1] = { label = Text.ui("Blood"), kind = "risky" }
    end
    if p.rep ~= nil and p.rep.level ~= nil and tostring(p.rep.level) ~= "" then
        list[#list + 1] = { label = Text.ui(tostring(p.rep.level)), kind = "rep" }
    end
    return list
end

return Read
