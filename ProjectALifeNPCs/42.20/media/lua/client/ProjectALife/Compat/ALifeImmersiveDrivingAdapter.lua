require "ProjectALife/Compat/ALifeCompatRegistry"
ProjectALife = ProjectALife or {}
if ProjectALife.ImmersiveDrivingAdapter ~= nil then return ProjectALife.ImmersiveDrivingAdapter end

local Registry = ProjectALife.CompatRegistry
local Adapter = { patches = {}, installed = false, suspended = false }
ProjectALife.ImmersiveDrivingAdapter = Adapter

function Adapter.page()
    if type(isServer) == "function" and isServer() == true then return nil end
    local values = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(values) == "table" and values.Compat_ImmersiveDriving == false then return nil end
    local compat = ProjectALife.ModCompat
    compat.refreshActiveSet()
    if not compat.isActive("ImmersiveDriving") then return nil end
    if type(PZAPI) ~= "table" or type(PZAPI.ModOptions) ~= "table"
            or type(PZAPI.ModOptions.getOptions) ~= "function" then return nil end
    local ok, page = pcall(PZAPI.ModOptions.getOptions, PZAPI.ModOptions, "ImmersiveDrivingCamera")
    if not ok or type(page) ~= "table" or page.modOptionsID ~= "ImmersiveDrivingCamera"
            or type(page.data) ~= "table" or type(page.dict) ~= "table" then return nil end
    return page
end

function Adapter.detect()
    return Adapter.page() ~= nil
end

function Adapter.escape(value)
    if type(value) ~= "string" then return value end
    local result, index = {}, 1
    while index <= #value do
        local char = string.sub(value, index, index)
        if char == "%" then
            result[#result + 1] = "%%"
            if string.sub(value, index + 1, index + 1) == "%" then index = index + 1 end
        else
            result[#result + 1] = char
        end
        index = index + 1
    end
    return table.concat(result)
end

function Adapter.sanitize(owner, key)
    local original = owner[key]
    local safe = Adapter.escape(original)
    if safe == original then return end
    Adapter.patches[#Adapter.patches + 1] = { owner = owner, key = key, original = original, safe = safe }
    owner[key] = safe
end

function Adapter.install()
    local page = Adapter.page()
    if page == nil then return false end
    Adapter.suspended = false
    for _, option in ipairs(page.data) do
        if type(option) == "table" then
            Adapter.sanitize(option, "name")
            Adapter.sanitize(option, "tooltip")
        end
    end
    Adapter.installed = true
    return true
end

function Adapter.undo()
    for index = #Adapter.patches, 1, -1 do
        local patch = Adapter.patches[index]
        if patch.owner[patch.key] == patch.safe then patch.owner[patch.key] = patch.original end
    end
    Adapter.patches = {}
    Adapter.installed, Adapter.suspended = false, true
end

function Adapter.boot()
    if Adapter.suspended then return end
    Adapter.install()
end

Registry.register({ id = "ImmersiveDriving", mods = { "ImmersiveDriving" }, phase = "client",
    detect = Adapter.detect, apply = Adapter.install, undo = Adapter.undo })

if type(Events) == "table" then
    for _, name in ipairs({ "OnGameBoot", "OnMainMenuEnter" }) do
        local event = Events[name]
        if event ~= nil and type(event.Add) == "function" then event.Add(Adapter.boot) end
    end
end
Adapter.boot()

return Adapter
