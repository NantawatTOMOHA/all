require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"

ProjectALife = ProjectALife or {}
if ProjectALife.MenuQuiet then return ProjectALife.MenuQuiet end

local Quiet = {
    fileName = "alife_menu_quiet.ini",
    owners = {},
    saved = nil,
    muted = false,
    manual = false,
    metrics = { muted = 0, restored = 0, refused = 0, recovered = 0, swept = 0, errors = 0 },
    sweepEvery = 30,
}
ProjectALife.MenuQuiet = Quiet

function Quiet.enabled()
    local experiments = ProjectALife.Experiments
    return type(experiments) ~= "table" or experiments.enabled("creatorhints_music_off")
end

function Quiet.core()
    if type(getCore) ~= "function" then return nil end
    local ok, core = pcall(getCore)
    if not ok or core == nil then return nil end
    if type(core.getOptionMusicVolume) ~= "function" or type(core.setOptionMusicVolume) ~= "function" then return nil end
    return core
end

function Quiet.volume()
    local core = Quiet.core()
    if core == nil then return nil end
    local ok, value = pcall(core.getOptionMusicVolume, core)
    if ok and type(value) == "number" then return value end
    return nil
end

function Quiet.setVolume(value)
    local core = Quiet.core()
    if core == nil then return false end
    local ok = pcall(core.setOptionMusicVolume, core, value)
    if not ok then Quiet.metrics.errors = Quiet.metrics.errors + 1 end
    return ok
end

function Quiet.writeMarker(value)
    if type(getFileWriter) ~= "function" then return false end
    local ok = pcall(function()
        local writer = getFileWriter(Quiet.fileName, true, false)
        if writer == nil then return end
        if value ~= nil then writer:write("volume = " .. tostring(value) .. "\n") end
        writer:close()
    end)
    return ok
end

function Quiet.readMarker()
    if type(getFileReader) ~= "function" then return nil end
    local found = nil
    pcall(function()
        local reader = getFileReader(Quiet.fileName, false)
        if reader == nil then return end
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local value = string.match(line, "^%s*volume%s*=%s*(%d+)%s*$")
            if value ~= nil then found = tonumber(value) end
        end
        reader:close()
    end)
    return found
end

function Quiet.indexOf(id)
    for index = 1, #Quiet.owners do
        if Quiet.owners[index].id == id then return index end
    end
    return nil
end

function Quiet.count()
    return #Quiet.owners
end

function Quiet.apply()
    if Quiet.muted or Quiet.manual or #Quiet.owners == 0 or not Quiet.enabled() then return false end
    local current = Quiet.volume()
    if current == nil then
        Quiet.metrics.refused = Quiet.metrics.refused + 1
        return false
    end
    if current <= 0 then return false end
    Quiet.writeMarker(current)
    if not Quiet.setVolume(0) or Quiet.volume() ~= 0 then
        Quiet.setVolume(current)
        Quiet.writeMarker(nil)
        Quiet.metrics.refused = Quiet.metrics.refused + 1
        return false
    end
    Quiet.saved, Quiet.muted = current, true
    Quiet.metrics.muted = Quiet.metrics.muted + 1
    return true
end

function Quiet.restore()
    if not Quiet.muted then return false end
    local value = Quiet.saved
    Quiet.muted, Quiet.saved = false, nil
    local current = Quiet.volume()
    if value ~= nil and (current == nil or current <= 0) then Quiet.setVolume(value) end
    Quiet.writeMarker(nil)
    Quiet.metrics.restored = Quiet.metrics.restored + 1
    return true
end

function Quiet.acquire(id, alive)
    if type(id) ~= "string" then return false end
    if Quiet.indexOf(id) == nil then Quiet.owners[#Quiet.owners + 1] = { id = id, alive = alive } end
    return Quiet.apply()
end

function Quiet.release(id)
    local index = Quiet.indexOf(id)
    if index == nil then return false end
    table.remove(Quiet.owners, index)
    if #Quiet.owners == 0 then
        Quiet.restore()
        Quiet.manual = false
    end
    return true
end

function Quiet.isMuted()
    return Quiet.muted
end

function Quiet.toggle()
    if #Quiet.owners == 0 then return false end
    if Quiet.muted then
        Quiet.restore()
        Quiet.manual = true
        return true
    end
    Quiet.manual = false
    return Quiet.apply()
end

function Quiet.sweep()
    if #Quiet.owners == 0 then
        if Quiet.muted then Quiet.restore() end
        return
    end
    for index = #Quiet.owners, 1, -1 do
        local owner = Quiet.owners[index]
        if type(owner.alive) == "function" then
            local ok, live = pcall(owner.alive)
            if not ok or live ~= true then
                Quiet.metrics.swept = Quiet.metrics.swept + 1
                table.remove(Quiet.owners, index)
            end
        end
    end
    if #Quiet.owners == 0 then
        Quiet.restore()
        Quiet.manual = false
    end
end

function Quiet.recover()
    if #Quiet.owners > 0 or Quiet.muted then return false end
    local value = Quiet.readMarker()
    if value == nil then return false end
    local current = Quiet.volume()
    if current ~= nil and current <= 0 and value > 0 then Quiet.setVolume(value) end
    Quiet.writeMarker(nil)
    Quiet.metrics.recovered = Quiet.metrics.recovered + 1
    return true
end

function Quiet.wrapStartPick()
    local pick = ProjectALife.UI2StartPick
    if type(pick) ~= "table" or pick.quietWrapped == true then return false end
    if type(pick.open) ~= "function" or type(pick.close) ~= "function" then return false end
    pick.quietWrapped = true
    local open, close = pick.open, pick.close
    pick.open = function(...)
        local result = open(...)
        if result == true then
            Quiet.acquire("startpick", Quiet.pickAlive)
        end
        return result
    end
    pick.close = function(...)
        local result = close(...)
        Quiet.release("startpick")
        return result
    end
    return true
end

function Quiet.pickAlive()
    local pick = ProjectALife.UI2StartPick
    return type(pick) == "table" and pick.panel ~= nil
end

Quiet.recover()
if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnPreUIDraw", "ALifeMenuQuiet", Quiet.sweep, { every = Quiet.sweepEvery })
end
if type(Events) == "table" and Events.OnMainMenuEnter and type(Events.OnMainMenuEnter.Add) == "function" then
    Events.OnMainMenuEnter.Add(Quiet.recover)
end

return Quiet
