BridgeDerpyAutodriveCompat = BridgeDerpyAutodriveCompat or {}

local C = BridgeDerpyAutodriveCompat
local INSTALLED_KEY = "__swmSeatPuppetCompat"
local RETRY_EVERY = 60
local RETRY_LIMIT = 600

C.orig = C.orig or {}
C.wrapped = C.wrapped or {}
C.ticks = 0
C.done = false

local function log(text)
    if BridgeLog ~= nil and type(BridgeLog.on) == "function" and BridgeLog.on() then
        print("[BridgeDerpyAutodrive] " .. tostring(text))
    end
end

local function puppet()
    if BridgeSeatPuppet == nil then return nil end
    return BridgeSeatPuppet.p
end

local function dropPuppet(ctrl)
    local p = puppet()
    if p == nil then return end
    if type(ctrl) ~= "table" then return end
    local list = ctrl.zombie
    if type(list) ~= "table" then return end
    local n = 0
    for i = 1, #list do
        local z = list[i]
        if z ~= p then
            n = n + 1
            list[n] = z
        end
    end
    for i = #list, n + 1, -1 do
        list[i] = nil
    end
    list[p] = nil
    if type(ctrl.frenet_cost) == "table" then
        ctrl.frenet_cost[p] = nil
    end
end

local function ctrlFor(self, splayer)
    if self == nil or splayer == nil then return nil end
    local data = self.data
    if type(data) ~= "table" then return nil end
    local ok, entry = pcall(function() return data[splayer:getPlayerNum()] end)
    if not ok or type(entry) ~= "table" then return nil end
    return entry.ctrl
end

local function makeWrapper(name)
    return function(self, splayer)
        local ctrl = ctrlFor(self, splayer)
        if ctrl ~= nil then dropPuppet(ctrl) end
        local a, b, c = C.orig[name](self, splayer)
        if ctrl ~= nil then dropPuppet(ctrl) end
        return a, b, c
    end
end

function C.install()
    local M = rawget(_G, "MapForNav")
    if type(M) ~= "table" then return false end
    if M[INSTALLED_KEY] == true then
        C.done = true
        return true
    end
    local names = {
        "update_nav_ctrl_pick_check1",
        "update_nav_ctrl_pick_check2",
        "update_nav_ctrl_pick_check3",
    }
    local wrapped = 0
    for _, name in ipairs(names) do
        local current = M[name]
        if type(current) == "function" then
            if current ~= C.wrapped[name] then
                C.orig[name] = current
                C.wrapped[name] = makeWrapper(name)
                M[name] = C.wrapped[name]
            end
            wrapped = wrapped + 1
        end
    end
    if wrapped == #names then
        M[INSTALLED_KEY] = true
        C.done = true
        log("seat puppet removed from autodrive cost list")
        return true
    end
    return false
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(C.install) end)
end

if Events ~= nil and Events.OnTick ~= nil then
    Events.OnTick.Add(function()
        if C.done then return end
        C.ticks = C.ticks + 1
        if C.ticks < RETRY_EVERY then return end
        C.ticks = 0
        if C.attempts == nil then C.attempts = 0 end
        C.attempts = C.attempts + 1
        if C.attempts > RETRY_LIMIT / RETRY_EVERY then
            C.done = true
            return
        end
        pcall(C.install)
    end)
end
