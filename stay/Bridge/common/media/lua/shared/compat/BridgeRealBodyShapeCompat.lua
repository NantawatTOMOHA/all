BridgeRealBodyShapeCompat = BridgeRealBodyShapeCompat or {}
local M = BridgeRealBodyShapeCompat

local FALLBACK_STEPS = {
    { kg = 52, name = "Thin" },
    { kg = 57.3333, name = "Thin-Normal 1/3" },
    { kg = 62.6667, name = "Thin-Normal 2/3" },
    { kg = 68, name = "Normal" },
    { kg = 73.4, name = "Normal-Fat 1/5" },
    { kg = 78.8, name = "Normal-Fat 2/5" },
    { kg = 84.2, name = "Normal-Fat 3/5" },
    { kg = 89.6, name = "Normal-Fat 4/5" },
    { kg = 95, name = "Fat" },
    { kg = 101, name = "Fat-Obese 1/5" },
    { kg = 107, name = "Fat-Obese 2/5" },
    { kg = 113, name = "Fat-Obese 3/5" },
    { kg = 119, name = "Fat-Obese 4/5" },
    { kg = 125, name = "Obese" },
}

local function activated()
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return end
        for i = 0, mods:size() - 1 do
            local id = tostring(mods:get(i))
            id = id:gsub("^[\\/]+", "")
            if id == "RealBodyShape" then
                on = true
                return
            end
        end
    end)
    return on
end

function M.active()
    if not activated() then return false end
    local ok, yes = pcall(function() return type(RealBodyShape) == "table" end)
    return ok and yes == true
end

function M.available()
    if not M.active() then return false end
    local ok, yes = pcall(function()
        return type(RealBodyShape.npcSetWeight) == "function"
            and type(RealBodyShape.npcSetHeight) == "function"
            and type(RealBodyShape.setZombieBody) == "function"
            and type(RealBodyShape.variantForKg) == "function"
            and type(RealBodyShape.patchAtLeast) == "function"
            and RealBodyShape.patchAtLeast(6, 9) == true
    end)
    return ok and yes == true
end

function M.steps()
    if M.active() and type(RealBodyShape.NPC_STEPS) == "table" then return RealBodyShape.NPC_STEPS end
    return FALLBACK_STEPS
end

function M.cleanWeight(value)
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    if n < 40 or n > 180 then return nil end
    return n
end

function M.cleanHeight(value)
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    if n < 0.85 or n > 1.15 then return nil end
    return n
end

local function appearanceOf(rec)
    local data = rawget(_G, "BridgeData")
    if type(data) ~= "table" or type(data.appearanceOf) ~= "function" then return nil end
    local ok, app = pcall(data.appearanceOf, rec)
    if not ok or type(app) ~= "table" then return nil end
    return app
end

function M.weightOf(rec)
    local app = appearanceOf(rec)
    if app == nil then return nil end
    return M.cleanWeight(app.rbsWeight)
end

function M.heightOf(rec)
    local app = appearanceOf(rec)
    if app == nil then return nil end
    return M.cleanHeight(app.rbsHeight)
end

function M.idFor(rec)
    local who = nil
    pcall(function()
        local data = rawget(_G, "BridgeData")
        if type(data) == "table" and type(data.me) == "function" then who = data.me() end
    end)
    if who == nil or who == "" then who = "local" end
    return "smw:" .. tostring(who)
end

function M.stepIndex(weight)
    local steps = M.steps()
    if weight == nil then
        for i = 1, #steps do
            if steps[i].kg == 68 then return i end
        end
        return 1
    end
    local best, bestD = 1, nil
    for i = 1, #steps do
        local d = math.abs((tonumber(steps[i].kg) or 0) - weight)
        if bestD == nil or d < bestD then
            best = i
            bestD = d
        end
    end
    return best
end

function M.apply(body, rec)
    if body == nil or not M.available() then return false end
    local okZ, isZ = pcall(instanceof, body, "IsoZombie")
    if not okZ or isZ ~= true then return false end
    local size = rawget(_G, "BridgeSizeMatterCompat")
    if type(size) ~= "table" or type(size.isCompanion) ~= "function" then return false end
    local okC, companion = pcall(size.isCompanion, body)
    if not okC or companion ~= true then return false end
    local weight = M.weightOf(rec)
    local height = M.heightOf(rec)
    if weight == nil then weight = 68 end
    if height == nil then height = 1.0 end
    local id = M.idFor(rec)
    local ok = pcall(function()
        RealBodyShape.npcSetWeight(body, weight, id, true)
        RealBodyShape.npcSetHeight(body, height, id)
    end)
    return ok
end

function M.token(weight, height)
    if weight == nil and height == nil then return "default" end
    local w = weight ~= nil and string.format("%.4f", weight) or ""
    local h = height ~= nil and string.format("%.4f", height) or ""
    return w .. "|" .. h
end

function M.fromToken(text)
    if type(text) ~= "string" or text == "" or #text > 64 then return nil, nil, false end
    if text == "default" then return nil, nil, true end
    local w, h = string.match(text, "^([^|]*)|([^|]*)$")
    if w == nil then return nil, nil, false end
    local weight = w ~= "" and tonumber(w) or nil
    local height = h ~= "" and tonumber(h) or nil
    if w ~= "" and weight == nil then return nil, nil, false end
    if h ~= "" and height == nil then return nil, nil, false end
    weight = M.cleanWeight(weight)
    height = M.cleanHeight(height)
    if weight == nil and height == nil then return nil, nil, false end
    return weight, height, true
end

return M
