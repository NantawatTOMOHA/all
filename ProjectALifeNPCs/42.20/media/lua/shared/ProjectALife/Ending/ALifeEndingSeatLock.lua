ProjectALife = ProjectALife or {}

if ProjectALife.EndingSeatLock ~= nil then return ProjectALife.EndingSeatLock end

local Lock = { active = false, installed = false, wrapped = 0, blocked = 0 }
ProjectALife.EndingSeatLock = Lock

function Lock.blocks(character)
    if Lock.active ~= true then return false end
    if type(getSpecificPlayer) ~= "function" or character ~= getSpecificPlayer(0) then return false end
    Lock.blocked = Lock.blocked + 1
    return true
end

function Lock.wrapValid(class)
    if type(class) ~= "table" or type(class.isValid) ~= "function" then return false end
    local original = class.isValid
    class.isValid = function(self)
        if Lock.blocks(self.character) then return false end
        return original(self)
    end
    Lock.wrapped = Lock.wrapped + 1
    return true
end

function Lock.wrapMenu(menu, name)
    if type(menu) ~= "table" or type(menu[name]) ~= "function" then return false end
    local original = menu[name]
    menu[name] = function(playerObj, ...)
        if Lock.blocks(playerObj) then return end
        return original(playerObj, ...)
    end
    Lock.wrapped = Lock.wrapped + 1
    return true
end

function Lock.install()
    if Lock.installed then return true end
    Lock.installed = true
    Lock.wrapValid(ISSwitchVehicleSeat)
    Lock.wrapValid(ISExitVehicle)
    Lock.wrapValid(ISEnterVehicle)
    for _, name in ipairs({ "onSwitchSeat", "onShowSeatUI", "onEnter", "onExit" }) do Lock.wrapMenu(ISVehicleMenu, name) end
    return true
end

function Lock.set(on)
    Lock.active = on == true
    if Lock.active then Lock.install() end
    return Lock.active
end

return Lock
