BridgeJomAgeCompat = BridgeJomAgeCompat or {}
local M = BridgeJomAgeCompat

M.wrapped = nil
M.original = nil
M.installed = false
M.ticks = 0
M.missingLogged = false

local function say(text)
    if BridgeLog ~= nil and type(BridgeLog.on) == "function" and BridgeLog.on() then
        print("[BridgeJomAgeCompat] " .. tostring(text))
    end
end

local function active()
    local data = rawget(_G, "BridgeData")
    if type(data) == "table" and type(data.animSetModActive) == "function" then
        local ok, yes = pcall(data.animSetModActive, "JomAgeZombies")
        if ok then return yes == true end
    end
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return end
        if type(mods) == "table" and type(mods.contains) ~= "function" then
            for _, value in ipairs(mods) do
                if value == "JomAgeZombies" or value == "\\JomAgeZombies" then
                    on = true
                    return
                end
            end
            return
        end
        on = mods:contains("JomAgeZombies") or mods:contains("\\JomAgeZombies")
    end)
    return on
end

local function isHer(z)
    if z == nil then return false end
    local module = rawget(_G, "BridgeCompanion")
    if type(module) ~= "table" or type(module.isBody) ~= "function" then return false end
    local ok, yes = pcall(module.isBody, z)
    return ok and yes == true
end

function M.install()
    if not active() then return false end
    local ok, Ages = pcall(require, "JomAgeZombies/Ages")
    if not ok or type(Ages) ~= "table" or type(Ages.isExcluded) ~= "function" then
        if not M.missingLogged then
            M.missingLogged = true
            say("Zombie Age Ages.isExcluded not found")
        end
        return false
    end
    if Ages.isExcluded == M.wrapped then return true end
    M.original = Ages.isExcluded
    M.wrapped = function(z)
        if z == nil then return false end
        if isHer(z) then return true end
        return M.original(z)
    end
    Ages.isExcluded = M.wrapped
    M.installed = true
    say("installed; companion body excluded from Zombie Age")
    return true
end

function M.tick()
    M.ticks = M.ticks + 1
    if M.installed then return end
    if M.ticks % 60 ~= 0 then return end
    pcall(M.install)
end

function M.status()
    local Ages = nil
    pcall(function() Ages = require "JomAgeZombies/Ages" end)
    return "active=" .. tostring(active())
        .. " installed=" .. tostring(M.installed)
        .. " wrapped=" .. tostring(Ages ~= nil and Ages.isExcluded == M.wrapped)
end

function M.selftest()
    local ok, Ages = pcall(require, "JomAgeZombies/Ages")
    if not ok or type(Ages) ~= "table" or type(Ages.isExcluded) ~= "function" then
        return "FAIL: Ages.isExcluded missing"
    end
    if Ages.isExcluded ~= M.wrapped then
        return "FAIL: not wrapped"
    end
    local module = rawget(_G, "BridgeCompanion")
    if type(module) ~= "table" or type(module.isBody) ~= "function" then
        return "FAIL: BridgeCompanion.isBody missing"
    end
    local original = module.isBody
    module.isBody = function() return true end
    local okCall, result = pcall(Ages.isExcluded, {})
    module.isBody = original
    if not okCall then return "FAIL: wrapper error" end
    if result ~= true then return "FAIL: wrapper did not exclude" end
    return "PASS"
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then
        Events.OnGameStart.Add(function() pcall(M.install) end)
    end
    if Events.OnServerStarted ~= nil then
        Events.OnServerStarted.Add(function() pcall(M.install) end)
    end
    if Events.OnTick ~= nil then
        Events.OnTick.Add(function() pcall(M.tick) end)
    end
end

return M
