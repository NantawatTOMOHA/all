pcall(require, "WolfBondRelationship/WBR_State")

WolfBondRelationship = WolfBondRelationship or {}
local WBR = WolfBondRelationship
WBR.ContextScanner = WBR.ContextScanner or {}
local Scanner = WBR.ContextScanner

-- v0.1c: never call optional Java/Lua stat methods unless the method exists.
-- In B42.20 the older getBoredom/getUnhappyness probes can be nil on some
-- objects; pcall still prints "Tried to call nil" in debug mode, so method
-- existence must be checked first.
local function safe(fn, fallback)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return fallback
end

-- HF81: B42.21 Java Stats values can be boxed Doubles; Kahlua tonumber()
-- does not always accept them, causing exhaustion and stress to read as zero.
local function numberValue(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return v + 0 end)
    if ok and type(n) == "number" then return n end
    ok, n = pcall(function() return tonumber(tostring(v)) end)
    if ok and n ~= nil then return n end
    return fallback
end

local function clamp(v,a,b)
    if WBR and type(WBR.Clamp) == "function" then
        return WBR.Clamp(numberValue(v, 0), a or 0, b or 100)
    end
    v = numberValue(v, 0)
    a = tonumber(a) or 0
    b = tonumber(b) or 100
    if v < a then return a end
    if v > b then return b end
    return v
end

local function method(obj, names, fallback)
    if not obj then return fallback end
    if type(names) ~= "table" then names = { names } end
    for _, name in ipairs(names) do
        local fn = obj[name]
        if fn ~= nil then
            local ok, result = pcall(fn, obj)
            if ok and result ~= nil then return result end
        end
    end
    return fallback
end

local function modData(character)
    if character and type(character.getModData) == "function" then
        return safe(function() return character:getModData() end, nil)
    end
    return nil
end

local function statsObj(character)
    if character and type(character.getStats) == "function" then
        return safe(function() return character:getStats() end, nil)
    end
    return nil
end

local function bodyDamageObj(character)
    if character and type(character.getBodyDamage) == "function" then
        return safe(function() return character:getBodyDamage() end, nil)
    end
    return nil
end


function Scanner.Scan(character)
    local md = modData(character)
    local stats = statsObj(character)
    local bd = bodyDamageObj(character)

    local stress = method(stats, "getStress", 0)
    local panic = method(stats, "getPanic", 0)
    local fatigue = method(stats, "getFatigue", 0)

    -- Different B42/legacy builds expose these under different names or not at all.
    local boredom = method(stats, { "getBoredom", "getBoredomLevel" }, 0)
    local unhappiness = method(stats, { "getUnhappiness", "getUnhappyness", "getUnhappy", "getUnhappinessLevel" }, 0)

    local health = method(bd, { "getOverallBodyHealth", "getHealth" }, 100)
    local medicalOpen, medicalSubstantial = 0, 0

    local bodyHygiene = md and (numberValue(md.WolfBondBodyHygiene) or numberValue(md.HML_BodyHygiene)) or nil
    local handHygiene = md and (numberValue(md.WolfBondHandHygiene) or numberValue(md.HML_HandHygiene)) or nil
    local oralHygiene = md and (numberValue(md.WolfBondOralHygiene) or numberValue(md.HML_OralHygiene)) or nil

    bodyHygiene = clamp(bodyHygiene or 70, 0, 100)
    handHygiene = clamp(handHygiene or 70, 0, 100)
    oralHygiene = clamp(oralHygiene or 70, 0, 100)

    local hoursSurvived = method(character, "getHoursSurvived", 0)
    local lastBrushHour = md and numberValue(md.HML_LastBrushHour or md.WolfBondLastBrushHour) or nil
    local lastBrushHours = 0
    if lastBrushHour ~= nil and lastBrushHour > -9000 then
        lastBrushHours = math.max(0, (numberValue(hoursSurvived, 0)) - lastBrushHour)
    elseif md and (md.WolfBondNeedBrushTeeth == true or (md.WolfBondPrivate and md.WolfBondPrivate.needBrushTeeth == true)) then
        lastBrushHours = 999
    end

    local dirtyHands = md and numberValue(md.WolfBondDirtyHands or md.HML_HandDirt) or nil
    dirtyHands = clamp(dirtyHands or (100 - handHygiene), 0, 100)
    local bodyGrime = clamp(100 - bodyHygiene, 0, 100)
    local zombieHands = md and numberValue(md.WolfBondZombieHandDirt or md.WolfBondZombieHands or 0) or 0
    local private = md and md.WolfBondPrivate or nil
    local anySoilage = md and (md.WolfBondSoiled == true or md.WolfBondNeedsTABASShower == true
        or md.WolfBondNeedsSceneShower == true or (private and private.needsTABASCleanup == true)) or false
    local hasUTI = md and (md.WolfBondUTI == true or md.TDDUP_UTI == true) or false
    local hasSepsis = md and (md.WolfBondSepsis == true or md.TDDUPSepsis == true or md.TDDUPSevereSepsis == true) or false
    local redDays = nil
    if WBR.RedDaysBridge and WBR.RedDaysBridge.GetStatus then
        redDays = safe(function() return WBR.RedDaysBridge.GetStatus(character) end, nil)
    end

    return {
        stress = numberValue(stress, 0),
        panic = numberValue(panic, 0),
        fatigue = numberValue(fatigue, 0),
        boredom = numberValue(boredom, 0),
        unhappiness = numberValue(unhappiness, 0),
        health = numberValue(health, 100),
        medicalOpenInjuries = numberValue(medicalOpen, 0),
        medicalSubstantialInjuries = numberValue(medicalSubstantial, 0),
        healthSource = "bodydamage",
        bodyHygieneScore = bodyHygiene,
        handHygieneScore = handHygiene,
        oralHygieneScore = oralHygiene,
        oralHygiene = oralHygiene,
        bodyGrime = bodyGrime,
        dirtyHands = dirtyHands,
        zombieHands = tonumber(zombieHands) or 0,
        lastBrushHours = lastBrushHours,
        anySoilage = anySoilage == true,
        hasUTI = hasUTI == true,
        hasSepsis = hasSepsis == true,
        redDays = redDays,
        hygieneScore = clamp((bodyHygiene + handHygiene + oralHygiene) / 3, 0, 100),
        severeSickness = md and md.TDDUPSevereSickness == true or false,
        source = "TDDUPMoodArcShim_hf56_gate_contract"
    }
end

function Scanner.BodyHygieneScore(character) return Scanner.Scan(character).bodyHygieneScore end
function Scanner.HandHygieneScore(character) return Scanner.Scan(character).handHygieneScore end
function Scanner.OralHygieneScore(character) return Scanner.Scan(character).oralHygieneScore end

function Scanner.HasHardPersonalSoilage(ctx)
    ctx = ctx or {}
    return (tonumber(ctx.bodyHygieneScore) or 100) < 25
        or (tonumber(ctx.handHygieneScore) or 100) < 20
        or (tonumber(ctx.oralHygieneScore) or 100) < 20
end

function Scanner.ApplyHygieneImpact(character, impact)
    local md = modData(character)
    if type(md) ~= "table" then return false end
    impact = impact or {}
    if impact.body then md.WolfBondBodyHygiene = clamp((tonumber(md.WolfBondBodyHygiene) or 70) + tonumber(impact.body), 0, 100) end
    if impact.hand then md.WolfBondHandHygiene = clamp((tonumber(md.WolfBondHandHygiene) or 70) + tonumber(impact.hand), 0, 100) end
    if impact.oral then md.WolfBondOralHygiene = clamp((tonumber(md.WolfBondOralHygiene) or 70) + tonumber(impact.oral), 0, 100) end
    return true
end

return Scanner
