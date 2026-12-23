local EVERY = 30
local tick = 0

local function enabled()
    local mod = rawget(_G, "BridgeAnimalsNoFear")
    return type(mod) == "table" and mod.npcCalm == true
end

local function clearVisual(a, mod)
    local changed = false
    local alerted = false
    pcall(function()
        if mod.isCompanionZombie(a.spottedChr) then
            a.spottedChr = nil
            changed = true
        end
    end)
    pcall(function()
        if mod.isCompanionZombie(a.alertedChr) then
            a.alertedChr = nil
            alerted = true
            changed = true
        end
    end)
    if alerted then pcall(function() a:setIsAlerted(false) end) end
    return changed
end

local function tickPass()
    if not enabled() then return end
    local mod = rawget(_G, "BridgeAnimalsNoFear")
    if mod == nil or type(mod.isProtectedAnimal) ~= "function" then return end
    if BridgeAnimalScan == nil or type(BridgeAnimalScan.each) ~= "function" then return end
    BridgeAnimalScan.each(function(e)
        local a = e.a
        if a == nil then return end
        local ok, protected = pcall(mod.isProtectedAnimal, a)
        if ok and protected == true and clearVisual(a, mod) then
            local log = rawget(_G, "BridgeLog")
            if type(log) == "table" and type(log.on) == "function" and log.on() then
                print("[BridgeAnimalsNoFear] client cleared companion alert")
            end
        end
    end, { tag = "tickPass" })
end

if Events ~= nil and Events.OnTick ~= nil then
    Events.OnTick.Add(function()
        if not enabled() then return end
        tick = tick + 1
        if tick % EVERY ~= 0 then return end
        pcall(tickPass)
    end)
end
