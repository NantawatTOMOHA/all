require "ProjectALife/Builder/ALifeBuildSession"
require "ProjectALife/Builder/ALifeBuildWindow"
require "ProjectALife/Builder/ALifeBuildTools"
require "ProjectALife/Builder/ALifeDevAccess"

ProjectALife = ProjectALife or {}

local Menu = {}
ProjectALife.BuilderMenu = Menu

function Menu.open(playerNum, square)
    return ALifeBuildWindow.open(playerNum, square)
end

function Menu.onKey(key)
    return ALifeBuildWindow.onKey(key)
end

local Guard = {
    installed = false,
    originals = {},
}
ProjectALife.BuilderClickGuard = Guard

function Guard.picks(window)
    return window ~= nil and window.mode ~= nil
end

function Guard.picking()
    if Guard.picks(ALifeBuildWindow ~= nil and ALifeBuildWindow.instance or nil) then return true end
    return Guard.picks(ALifeStampWindow ~= nil and ALifeStampWindow.instance or nil)
end

function Guard.doClick(object, x, y)
    if Guard.picking() then return end
    return Guard.originals.doClick(object, x, y)
end

function Guard.doDoubleClick(object, x, y)
    if Guard.picking() then return end
    return Guard.originals.doDoubleClick(object, x, y)
end

function Guard.doClickSpecificObject(object, playerNum, playerObj)
    if Guard.picking() then return true end
    return Guard.originals.doClickSpecificObject(object, playerNum, playerObj)
end

function Guard.wrap(name)
    local current = ISObjectClickHandler[name]
    if type(current) ~= "function" or current == Guard[name] then return end
    Guard.originals[name] = current
    ISObjectClickHandler[name] = Guard[name]
end

function Guard.install()
    if Guard.installed or type(ISObjectClickHandler) ~= "table" or not ProjectALife.BuilderAccess.switchOn() then return end
    Guard.wrap("doClick")
    Guard.wrap("doDoubleClick")
    Guard.wrap("doClickSpecificObject")
    Guard.installed = true
end

if Events ~= nil then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Guard.install) end
    if Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(Menu.onKey) end
end

return Menu
