require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Audio/ALifeInteractionCues"

ProjectALife = ProjectALife or {}

local Cues = {
    reach = { ArmourFirearmHitMetal = 45, ArmourMeleeHitMetal = 40, ArmourBreakMetal = 45, SmashWindow = 40 },
    layers = { ArmourFirearmHitMetal = 4, ArmourMeleeHitMetal = 3, ArmourBreakMetal = 2 },
    gain = { ArmourFirearmHitMetal = 1.6, ArmourMeleeHitMetal = 1.4, ArmourBreakMetal = 1.3 },
    radius = { ArmourFirearmHitMetal = 45, ArmourMeleeHitMetal = 40, ArmourBreakMetal = 45 },
    relayTiles = 60,
    relayPerSecond = 20,
    visor = {},
    visorCount = 0,
    visorCap = 64,
    relays = {},
    adapters = {},
    metrics = { played = 0, sent = 0, heard = 0, far = 0, refused = 0, relayed = 0, relayRefused = 0 },
}
ProjectALife.HeavyCues = Cues

function Cues.known(id)
    return type(id) == "string" and Cues.reach[id] ~= nil
end

function Cues.server()
    return type(isServer) == "function" and isServer() == true
end

function Cues.remoteClient()
    return type(isClient) == "function" and isClient() == true and not Cues.server()
end

function Cues.audience(x, y, z, id)
    local result, reach = {}, Cues.reach[id] or 0
    local base = ProjectALife.InteractionCues
    if reach <= 0 or base == nil then return result end
    local limit = reach * reach
    for _, player in ipairs(base.listeners()) do
        local px, py, pz = base.pointOf(player)
        if px ~= nil and (px - x) ^ 2 + (py - y) ^ 2 <= limit and math.abs(pz - z) <= 4 then
            result[#result + 1] = player
        end
    end
    return result
end

function Cues.playLocal(id, x, y, z)
    if type(Cues.adapters.playLocal) == "function" then return Cues.adapters.playLocal(id, x, y, z) ~= false end
    if type(getSoundManager) ~= "function" then return false end
    local manager = getSoundManager()
    if manager == nil or type(manager.PlayWorldSoundImpl) ~= "function" then return false end
    local fx, fy, fz = math.floor(x), math.floor(y), math.floor(z)
    local radius, layers = 20, 1
    local exp = ProjectALife.Experiments
    if exp == nil or type(exp.enabled) ~= "function" or exp.enabled("jugg_clang_loud") then
        radius, layers = Cues.radius[id] or 20, Cues.layers[id] or 1
        if layers > 1 and (exp == nil or type(exp.enabled) ~= "function" or exp.enabled("clang_layer_throttle")) then
            local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
            if now - (Cues.lastLayerAt or -1e9) < (Cues.layerGapMs or 70) then layers = 1 else Cues.lastLayerAt = now end
        end
    end
    local gain = (type(Cues.gain) == "table" and Cues.gain[id]) or 1
    local ok = ProjectALife.SoundVolume.playWorld("combat", id, fx, fy, fz, radius, gain)
    for _ = 2, layers do ProjectALife.SoundVolume.playWorld("combat", id, fx, fy, fz, radius, gain) end
    return ok
end

function Cues.message(id, x, y, z, extra)
    local message = { id = id, x = x, y = y, z = z }
    if type(extra) == "table" then message.uid, message.visor = extra.uid, extra.visor end
    return message
end

function Cues.send(listeners, message)
    if type(sendServerCommand) ~= "function" then return 0 end
    local sent = 0
    for _, player in ipairs(listeners) do
        if pcall(sendServerCommand, player, "ProjectALife", "heavyCue", message) == true then sent = sent + 1 end
    end
    Cues.metrics.sent = Cues.metrics.sent + sent
    return sent
end

function Cues.playAt(object, id, extra)
    local base = ProjectALife.InteractionCues
    local x, y, z
    if base ~= nil then x, y, z = base.pointOf(object) end
    if x == nil or not Cues.known(id) then
        Cues.metrics.refused = Cues.metrics.refused + 1
        return false, "invalid"
    end
    local message = Cues.message(id, x, y, z, extra)
    if Cues.server() then
        local listeners = Cues.audience(x, y, z, id)
        if #listeners == 0 then
            Cues.metrics.far = Cues.metrics.far + 1
            return false, "far"
        end
        local ok = Cues.send(listeners, message) > 0
        if ok then Cues.metrics.played = Cues.metrics.played + 1 end
        return ok, "sent"
    end
    Cues.note(message)
    local ok = Cues.playLocal(id, x, y, z)
    if Cues.remoteClient() and type(sendClientCommand) == "function" and type(getPlayer) == "function" then
        local player = getPlayer()
        if player ~= nil then pcall(sendClientCommand, player, "ProjectALife", "heavyCueRelay", message) end
    end
    if ok then Cues.metrics.played = Cues.metrics.played + 1 end
    return ok, "local"
end

function Cues.note(message)
    if type(message) ~= "table" or message.uid == nil or type(message.visor) ~= "string" then return false end
    local uid = tostring(message.uid)
    if Cues.visor[uid] == nil then
        Cues.visorCount = Cues.visorCount + 1
        if Cues.visorCount > Cues.visorCap then Cues.visor, Cues.visorCount = {}, 1 end
    end
    Cues.visor[uid] = message.visor
    return true
end

function Cues.valid(arguments)
    if type(arguments) ~= "table" or not Cues.known(arguments.id) then return nil end
    local x, y, z = tonumber(arguments.x), tonumber(arguments.y), tonumber(arguments.z)
    if x == nil or y == nil or z == nil or x ~= x or y ~= y or z ~= z or math.abs(x) > 1000000
            or math.abs(y) > 1000000 or math.abs(z) > 64 then return nil end
    return x, y, z
end

function Cues.onServerCommand(module, command, arguments)
    if module ~= "ProjectALife" or command ~= "heavyCue" then return false end
    local x, y, z = Cues.valid(arguments)
    if x == nil then return false end
    Cues.note(arguments)
    local ok = Cues.playLocal(arguments.id, x, y, z)
    if ok then Cues.metrics.heard = Cues.metrics.heard + 1 end
    return ok
end

function Cues.onClientCommand(module, command, player, arguments)
    if module ~= "ProjectALife" or command ~= "heavyCueRelay" then return false end
    local x, y, z = Cues.valid(arguments)
    local base = ProjectALife.InteractionCues
    local px, py
    if base ~= nil and player ~= nil then px, py = base.pointOf(player) end
    local now = type(getTimestampMs) == "function" and tonumber(getTimestampMs()) or 0
    local key = tostring(player)
    local slot = Cues.relays[key]
    if slot == nil or now - slot.atMs >= 1000 or now < slot.atMs then slot = { atMs = now, count = 0 } Cues.relays[key] = slot end
    slot.count = slot.count + 1
    if x == nil or px == nil or (px - x) ^ 2 + (py - y) ^ 2 > Cues.relayTiles ^ 2 or slot.count > Cues.relayPerSecond then
        Cues.metrics.relayRefused = Cues.metrics.relayRefused + 1
        return false
    end
    local listeners = Cues.audience(x, y, z, arguments.id)
    local others = {}
    for _, listener in ipairs(listeners) do if listener ~= player then others[#others + 1] = listener end end
    Cues.metrics.relayed = Cues.metrics.relayed + 1
    return Cues.send(others, Cues.message(arguments.id, x, y, z, arguments)) > 0
end

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" and Cues.remoteClient() then
        Events.OnServerCommand.Add(Cues.onServerCommand)
    end
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" and Cues.server() then
        Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Cues.onClientCommand", Cues.onClientCommand) or Cues.onClientCommand)
    end
end

return Cues
