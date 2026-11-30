require "ProjectALife/Compat/ALifeCompatRegistry"

ProjectALife = ProjectALife or {}
if ProjectALife.MutantsAdapter ~= nil then return ProjectALife.MutantsAdapter end
local Registry = ProjectALife.CompatRegistry
local Adapter = { installed = false, known = {}, knownCount = 0, knownCap = 64 }
ProjectALife.MutantsAdapter = Adapter

function Adapter.remember(outfit, kind)
    if kind == nil then
        if Adapter.known[outfit] ~= nil then Adapter.knownCount = Adapter.knownCount - 1 end
        Adapter.known[outfit] = nil
        return
    end
    if Adapter.known[outfit] == nil then
        if Adapter.knownCount >= Adapter.knownCap then Adapter.known, Adapter.knownCount = {}, 0 end
        Adapter.knownCount = Adapter.knownCount + 1
    end
    Adapter.known[outfit] = kind
end

function Adapter.kind(zombie)
    if not Adapter.installed then return nil end
    if Registry.isOurs(zombie) then return nil end
    local outfit = Registry.ask(zombie, "getOutfitName")
    if type(outfit) ~= "string" or outfit == "" then return nil end
    local partner = PZTheMutants
    local identity = type(partner) == "table" and partner.Identity or nil
    if type(identity) ~= "table" or type(identity.getMutantTypeForOutfit) ~= "function" then
        return Adapter.known[outfit]
    end
    local ok, kind = pcall(identity.getMutantTypeForOutfit, outfit)
    if not ok then return Adapter.known[outfit] end
    if type(kind) ~= "string" or kind == "" then kind = nil end
    Adapter.remember(outfit, kind)
    return kind
end

function Adapter.protects(zombie)
    if not Adapter.installed or Registry.isOurs(zombie) then return false end
    local kind = Adapter.kind(zombie)
    local partner = PZTheMutants
    if type(partner) ~= "table" then return kind ~= nil end
    if type(isClient) == "function" and isClient() == true then
        local network = partner.ClientNetwork
        if type(network) ~= "table" or type(network.getActionState) ~= "function" then return kind ~= nil end
        local id = Registry.ask(zombie, "getOnlineID")
        if type(id) ~= "number" or id < 0 then return kind ~= nil end
        local ok, state = pcall(network.getActionState, id)
        if not ok then return kind ~= nil end
        return state ~= nil
    end
    local presentation = partner.ActionPresentation
    if type(presentation) ~= "table" or type(presentation.active) ~= "table" then return kind ~= nil end
    return presentation.active[zombie] ~= nil
end

function Adapter.forcePose(zombie, bite, now, window)
    if Adapter.kind(zombie) == nil or Adapter.protects(zombie) then return false end
    if type(bite) ~= "table" or not Registry.isOurs(bite.actor) then return false end
    local opened = tonumber(bite.openedAtMs)
    window = tonumber(window)
    if opened == nil or window == nil or type(now) ~= "number" or now - opened < window * 0.5 then return false end
    bite.forced = true
    return true
end

function Adapter.detect()
    return true
end

function Adapter.install()
    Adapter.installed = true
    return true
end

function Adapter.undo()
    Adapter.installed = false
    Adapter.known, Adapter.knownCount = {}, 0
end

Registry.register({ id = "PZTheMutants", mods = { "PZTheMutants" }, phase = "client",
    detect = Adapter.detect, apply = Adapter.install, undo = Adapter.undo })

return Adapter
