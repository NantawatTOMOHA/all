require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Interface/ALifeSandboxSlimData"

ProjectALife = ProjectALife or {}

local Slim = ProjectALife.SandboxSlim or {}
ProjectALife.SandboxSlim = Slim
Slim.data = ProjectALife.SandboxSlimData
Slim.installed = Slim.installed == true
Slim.metrics = Slim.metrics or { calls = 0, kept = 0, hidden = 0, faults = 0 }

function Slim.isAlife(name)
    return type(name) == "string" and string.sub(name, 1, 5) == "ALife"
end

function Slim.filter(pages)
    if type(pages) ~= "table" then return pages end
    local found, sources, rest, total = {}, {}, {}, 0
    for index = 1, #pages do
        local page = pages[index]
        local settings = type(page) == "table" and page.settings or nil
        local mine = false
        if type(settings) == "table" then
            for position = 1, #settings do
                local setting = settings[position]
                if type(setting) == "table" and Slim.isAlife(setting.name) then
                    mine = true
                    total = total + 1
                    found[setting.name] = setting
                    sources[setting.name] = page
                end
            end
        end
        if not mine then rest[#rest + 1] = page end
    end
    if total == 0 then return pages end
    local out, used, shown = {}, {}, 0
    for index = 1, #rest do out[#out + 1] = rest[index] end
    local groups = Slim.data.groups
    for index = 1, #groups do
        local group = groups[index]
        local list = {}
        for position = 1, #group.keys do
            local name = group.keys[position]
            local setting = found[name]
            if setting ~= nil and used[name] == nil then
                used[name] = true
                list[#list + 1] = setting
            end
        end
        if #list > 0 then
            local page = {}
            local source = sources[group.from]
            if source ~= nil then
                for key, value in pairs(source) do page[key] = value end
            end
            page.settings = list
            if page.name == nil then page.name = group.id end
            out[#out + 1] = page
            shown = shown + #list
        end
    end
    if shown == 0 then return pages end
    Slim.metrics.kept = shown
    Slim.metrics.hidden = total - shown
    return out
end

Slim.fullDepth = Slim.fullDepth or 0

function Slim.showAll()
    if not ProjectALife.Experiments.enabled("sandbox_vis") then return false end
    if Slim.fullDepth > 0 then return true end
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.sandboxFull) == "function" and prefs.sandboxFull() == true
end

function Slim.installAdmin()
    if Slim.adminInstalled then return true end
    local class = ISServerSandboxOptionsUI
    if type(class) ~= "table" or type(class.createChildren) ~= "function" then return false end
    local original = class.createChildren
    class.createChildren = function(self, ...)
        Slim.fullDepth = Slim.fullDepth + 1
        local ok, err = pcall(original, self, ...)
        Slim.fullDepth = Slim.fullDepth - 1
        if not ok then error(err, 0) end
    end
    Slim.adminInstalled = true
    return true
end

function Slim.install()
    Slim.installAdmin()
    if Slim.installed then return true end
    if type(ServerSettingsScreen) ~= "table" or type(ServerSettingsScreen.getSandboxSettingsTable) ~= "function" then return false end
    local original = ServerSettingsScreen.getSandboxSettingsTable
    ServerSettingsScreen.getSandboxSettingsTable = function(...)
        local pages = original(...)
        if not ProjectALife.Experiments.enabled("sandbox2_slim") then return pages end
        if Slim.showAll() then return pages end
        Slim.metrics.calls = Slim.metrics.calls + 1
        local ok, result = pcall(Slim.filter, pages)
        if ok and type(result) == "table" then return result end
        Slim.metrics.faults = Slim.metrics.faults + 1
        return pages
    end
    Slim.installed = true
    return true
end

Slim.install()

if type(Events) == "table" then
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Slim.installAdmin) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Slim.installAdmin) end
end

return Slim
