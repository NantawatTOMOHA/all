-- Night lights (shared): residents don't shine a flashlight around their own base's rooms at night.
-- The beam is A-Life's NightKit (client ProjectALife/Shells/ALifeNightKit.lua): from 19:00 to 07:00 it puts a radius-9
-- light a few tiles ahead of every shell this machine runs whose modData ProjectALifeFlashlight is true, re-reading the
-- flag every 12 ticks and taking the light away from a shell that no longer has it. The flag is set as the shell spawns
-- (ShellAdapter.carriesLight: memory.flashlight, else a hash of the groupId: about half of all bases, every resident of
-- them), and nothing ever looks at where the NPC is. So residents sitting or asleep in the quarters, or idling in the
-- house, lit up the rooms around them all night, over the lights players had placed.
-- Here, once a second on the machine running the NPC's AI (J.aiUids: the owning MP client, single player), for residents
-- and our visiting traders (Traders' memory.jimmyTrader), by sandbox Residents_Flashlights:
--   1 (default) indoors never: the flag is taken off a resident asleep, lying or sitting (QuietSleep's Q.asleep and
--     Q.seated: not a standing act such as a smoke or a drink in the yard), or inside one of their base's buildings (a main or quarters area; a quarters room on its own floor),
--     and off a trader inside any base's building; put back (carriesLight, A-Life's own answer) once they're out of it:
--     on a post in the yard, on patrol, escorting a player, on a trip;
--   2 always: A-Life's own way (a flag we took off is put back);
--   3 never: the flag stays off for them everywhere.
-- Only the shell's flag is touched, never memory.flashlight: A-Life's Perception also reads it for night sight (20 tiles
-- with a light, 12 without), so clearing it would have made guards worse at night. A flag we took off is put back only
-- by us (one A-Life dropped itself - its visitor life seats a guest without one - stays dropped). Numbers and the why in
-- docs/tuning.md ("Night lights").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/QuietSleep"
local J = ProjectALifeJimmy
local R = J.Residents

local NL = R.nightLights or {}
R.nightLights = NL

NL.everyMs = 1000
NL.nextMs = NL.nextMs or 0
NL.modes = { indoors = 1, always = 2, never = 3 }
NL.cleared = NL.cleared or {}   -- uid -> the shell whose flag we took off (put back only by us, only on that body)
NL.metrics = NL.metrics or { off = 0, back = 0 }

function NL.mode()
    local v = math.floor(tonumber(J.opt("Residents_Flashlights", NL.modes.indoors)) or NL.modes.indoors)
    if v < 1 or v > 3 then return NL.modes.indoors end
    return v
end

local function xyz(shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return math.floor(x), math.floor(y), J.floorOf(z)
end

-- A visiting trader of ours: their visit on the record (straight, or the relay's copy).
function NL.trader(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if m == nil then return false end
    local info = type(m.jimmyTrader) == "table" and m.jimmyTrader or nil
    if info == nil then
        local relay = J.relayCopy(m) or nil
        info = relay ~= nil and type(relay.jimmyTrader) == "table" and relay.jimmyTrader or nil
    end
    return info ~= nil and J.TraderGoods.isTrader(info.kind)
end

-- Is (x, y) on floor z inside a building area (main or quarters) of any base? A quarters area dragged out only where the
-- square is indoors (BaseAreas.coversBuilding): outdoors in a camp, a light is as outdoors anywhere.
function NL.inAnyBuilding(x, y, z)
    local B = J.BaseAreas
    if B == nil or type(B.list) ~= "function" then return false end
    for _, a in ipairs(B.list()) do
        if B.coversBuilding(a, x, y, z) then return true end
    end
    return false
end

-- Should this NPC's shell carry no light now? nil: not ours to decide (not a resident or trader of ours).
function NL.dark(record, shell, mode)
    local resident = J.enabled("residents") and R.residentOf(record) or nil
    local trader = resident == nil and NL.trader(record)
    if resident == nil and not trader then return nil end
    mode = mode or NL.mode()
    if mode == NL.modes.always then return false end
    if mode == NL.modes.never then return true end
    local Q = R.quietSleep
    local x, y, z = xyz(shell)
    if trader then return x ~= nil and NL.inAnyBuilding(x, y, z) end
    if Q ~= nil and Q.seated(shell) then return true end
    if Q ~= nil then
        local ok, asleep = pcall(Q.asleep, record, shell)
        if ok and asleep then return true end
    end
    if x == nil then return false end
    return Q ~= nil and Q.inBuilding(resident.baseId, x, y, z) == true
end

-- Take the light off (A-Life 1.4's ShellAdapter.dropFlashlight where it has one) or put back what we took.
function NL.apply(uid, record, shell, mode)
    local dark = NL.dark(record, shell, mode)
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" then return nil end
    local mine = NL.cleared[uid]
    if mine ~= nil and mine ~= shell then NL.cleared[uid], mine = nil, nil end   -- (a new body: A-Life set its flag afresh)
    if dark == true then
        if data.ProjectALifeFlashlight == nil then return "dark" end
        local adapter = ProjectALife and ProjectALife.ShellAdapter
        if type(adapter) == "table" and type(adapter.dropFlashlight) == "function" then pcall(adapter.dropFlashlight, shell) end
        data.ProjectALifeFlashlight = nil
        NL.cleared[uid] = shell
        NL.metrics.off = NL.metrics.off + 1
        return "off"
    end
    if mine == nil then return nil end
    NL.cleared[uid] = nil
    local adapter = ProjectALife and ProjectALife.ShellAdapter
    local carries = false
    if type(adapter) == "table" and type(adapter.carriesLight) == "function" then
        local ok, yes = pcall(adapter.carriesLight, record)
        carries = ok and yes == true
    end
    data.ProjectALifeFlashlight = carries or nil
    if carries then NL.metrics.back = NL.metrics.back + 1 end
    return carries and "back" or nil
end

function NL.tick(now)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if type(actors) ~= "table" then return 0 end
    local read = type(actors.peek) == "function" and actors.peek or actors.read
    if type(read) ~= "function" then return 0 end
    local mode, n, live = NL.mode(), 0, {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local ok, record = pcall(read, uid)
        local shell = ok and type(record) == "table" and record.lifecycle == "active" and J.shellOf(uid) or nil
        if shell ~= nil then
            local okA, did = pcall(NL.apply, uid, record, shell, mode)
            if okA and (did == "off" or did == "back") then n = n + 1 end
        end
    end
    for uid in pairs(NL.cleared) do if not live[uid] then NL.cleared[uid] = nil end end
    return n
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        local now = J.nowMs()
        if now < NL.nextMs then return end
        NL.nextMs = now + NL.everyMs
        local ok, err = pcall(NL.tick, now)
        if not ok then J.log("residents night lights failed: " .. tostring(err)) end
    end)
end

return NL
