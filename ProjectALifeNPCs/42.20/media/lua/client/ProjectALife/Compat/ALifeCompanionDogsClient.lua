require "ProjectALife/Compat/ALifeCompanionDogsAdapter"

local Adapter = ProjectALife.CompanionDogsAdapter
if Adapter.clientLoaded then return Adapter end
Adapter.clientLoaded = true
Adapter.biteReach = 4
Adapter.grudgeMs = 12000

function Adapter.noteBite(args)
    local CD = CompanionDogs
    if not Adapter.installed or type(CD) ~= "table" or type(args) ~= "table" then return false end
    if type(args.uid) ~= "string" or tonumber(args.dog) == nil then return false end
    local executor, perception = ProjectALife.Executor, ProjectALife.Perception
    if type(executor) ~= "table" or type(executor.executed) ~= "table" then return false end
    if type(perception) ~= "table" or type(perception.noteAttacker) ~= "function" then return false end
    local entry = executor.executed[args.uid]
    local shell = type(entry) == "table" and entry.shell or nil
    local dog = type(getAnimal) == "function" and getAnimal(tonumber(args.dog)) or nil
    if shell == nil or dog == nil or not (CD.isDog(dog) and CD.isCompanion(dog)) then return false end
    if CD.dist2D(dog, shell) > Adapter.biteReach then return false end
    perception.noteAttacker(args.uid, dog, Adapter.grudgeMs, "player")
    return true
end

function Adapter.onServerCommand(module, command, args)
    if module ~= Adapter.module or command ~= "dogBit" then return end
    pcall(Adapter.noteBite, args)
end

if type(isServer) == "function" and not isServer() and type(Events) == "table" and Events.OnServerCommand ~= nil then
    Events.OnServerCommand.Add(Adapter.onServerCommand)
end

return Adapter
