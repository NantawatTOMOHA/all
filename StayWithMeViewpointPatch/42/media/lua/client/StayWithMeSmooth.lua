--[[
    Sim Life - smoother with big hordes.
    Stay With Me (Bridge) runs a check on EVERY zombie, every frame, to find which zombie is secretly her body.
    With a horde round you that's hundreds of checks a second for zombies that aren't her.
    Here: her own body is still checked every frame (moving, fighting - all the same). Every other zombie is
    only looked at about twice a second. Multiplayer, or before her body is found: Bridge runs exactly as before.
]]
local EVERY = 30   -- other zombies: Bridge's check runs once every 30 of their updates (~0.5 s)

local count = setmetatable({}, { __mode = "k" })
local original = nil

local function smooth(z)
    local B = Bridge
    if not B or not original then return end
    if B.mp or B.body == nil or z == B.body then return original(z) end
    local n = (count[z] or 0) + 1
    if n < EVERY then count[z] = n return end
    count[z] = 0
    return original(z)
end

local function install()
    if not Bridge or type(Bridge.onZombieUpdate) ~= "function" then return end
    if Bridge.onZombieUpdate == smooth then return end
    original = Bridge.onZombieUpdate
    for _ = 1, 3 do pcall(Events.OnZombieUpdate.Remove, original) end
    pcall(Events.OnZombieUpdate.Remove, smooth)
    Events.OnZombieUpdate.Add(smooth)
    print("[Sim Life] smoother zombie checks on (her body every frame, other zombies ~2x a second)")
end

-- Bridge adds its handler again at game start, so we swap in after it (and once more a moment later to be safe).
Events.OnGameStart.Add(install)
local wait = 0
local function later()
    wait = wait + 1
    if wait < 120 then return end
    Events.OnTick.Remove(later)
    install()
end
Events.OnGameStart.Add(function() Events.OnTick.Add(later) end)
